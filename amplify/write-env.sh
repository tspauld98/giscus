#!/usr/bin/env bash
# Writes .env.production from the environment variables set in the Amplify
# console. Amplify exposes console variables to the build, but not to the
# Next.js server at runtime, so giscus would start without its secrets.
# Next.js loads .env.production at build time and bundles it with the server.
#
# The GitHub App private key is multi-line, which the Amplify console handles
# badly, so store it base64-encoded as GITHUB_PRIVATE_KEY_BASE64:
#   base64 -w0 your-app.private-key.pem     (Linux)
#   base64 -i your-app.private-key.pem      (macOS)
set -euo pipefail

OUT=".env.production"
: > "$OUT"

required=(
  GITHUB_APP_ID
  GITHUB_CLIENT_ID
  GITHUB_CLIENT_SECRET
  GITHUB_PRIVATE_KEY_BASE64
  ENCRYPTION_PASSWORD
  NEXT_PUBLIC_GISCUS_APP_HOST
)

optional=(
  ORIGINS
  ORIGINS_REGEX
  NEXT_PUBLIC_REVALIDATE_FIRST_PAGE
  NEXT_PUBLIC_DEMO_REPO
  NEXT_PUBLIC_DEMO_REPO_ID
  NEXT_PUBLIC_DEMO_CATEGORY_ID
  SUPABASE_URL
  SUPABASE_KEY
  SUPABASE_INSTALLATION_ACCESS_TOKENS_TABLE
  VALKEY_URL
  VALKEY_PREFIX
)

missing=()
for name in "${required[@]}"; do
  [[ -n "${!name:-}" ]] || missing+=("$name")
done
if (( ${#missing[@]} )); then
  echo "ERROR: set these environment variables in the Amplify console: ${missing[*]}" >&2
  exit 1
fi

# Values are single-quoted so JSON values such as ORIGINS keep their double
# quotes. Next.js still expands $NAME references inside them, so every $ is
# escaped as \$. A single quote inside a value can't be represented, so reject
# it rather than write a broken file.
write_var() {
  local name="$1" value="${!1}"
  if [[ "$value" == *"'"* || "$value" == *$'\n'* ]]; then
    echo "ERROR: $name must be a single line without single quotes." >&2
    exit 1
  fi
  printf "%s='%s'\n" "$name" "${value//\$/\\\$}" >> "$OUT"
}

for name in "${required[@]}" "${optional[@]}"; do
  [[ "$name" == GITHUB_PRIVATE_KEY_BASE64 ]] && continue
  [[ -n "${!name:-}" ]] && write_var "$name"
done

# Decode the key and write it on one line with \n escapes inside double
# quotes, which Next.js expands back into real newlines.
key="$(printf '%s' "$GITHUB_PRIVATE_KEY_BASE64" | base64 -d)" || {
  echo "ERROR: GITHUB_PRIVATE_KEY_BASE64 is not valid base64." >&2
  exit 1
}
if [[ "$key" != *"-----BEGIN"*"PRIVATE KEY-----"* ]]; then
  echo "ERROR: GITHUB_PRIVATE_KEY_BASE64 does not decode to a PEM private key." >&2
  exit 1
fi
printf 'GITHUB_PRIVATE_KEY="%s"\n' "$(printf '%s\n' "$key" | awk '{printf "%s\\n", $0}')" >> "$OUT"

echo "Wrote $OUT with: $(cut -d= -f1 "$OUT" | tr '\n' ' ')"
