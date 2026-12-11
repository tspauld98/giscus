# Deploying this giscus fork on AWS Amplify Hosting

This fork adds four files to upstream [giscus](https://github.com/giscus/giscus)
so it deploys to AWS Amplify Hosting with no code changes:

| File | Purpose |
| --- | --- |
| `amplify.yml` | Build settings: Node 22, git submodules, `yarn build`. |
| `amplify/write-env.sh` | Copies the Amplify console variables into `.env.production` so the Next.js server can read them at runtime, and decodes the GitHub App private key. |
| `customHttp.yml` | Adds the CORS header the standard giscus embed needs on `client.js`. Vercel sends it automatically; Amplify doesn't. |
| `AMPLIFY.md` | This guide. |

`.gitignore` also ignores the generated `.env.production`. Everything else is
upstream, so syncing the fork stays conflict-free.

Amplify builds and runs giscus as a managed Next.js server-side app: no
servers, containers or load balancers to maintain. Each push to `main`
redeploys.

---

## 1. Pick the URL for your instance

You need the final URL before creating the GitHub App, because it's part of
the OAuth callback. Use either:

- **A custom domain** (recommended), e.g. `https://comments.example.com`.
  You'll attach it to Amplify in step 5.
- **The Amplify default domain**, e.g. `https://main.d1abc2def3.amplifyapp.com`.
  You only learn this after creating the Amplify app, so do step 4 first and
  come back.

The rest of this guide calls it `https://YOUR-GISCUS-HOST`.

## 2. Create a GitHub App

Follow [SELF-HOSTING.md](SELF-HOSTING.md#create-a-new-github-app), with these
settings:

- **Homepage URL:** `https://YOUR-GISCUS-HOST`
- **Callback URL:** `https://YOUR-GISCUS-HOST/api/oauth/authorized`
- **Expire user authorization tokens:** unchecked
- **Request user authorization (OAuth) during installation:** unchecked
- **Webhook:** uncheck *Active*
- **Repository permissions → Discussions:** *Read and write* (nothing else)
- **Where can this GitHub App be installed?** *Only on this account*

After creating it:

1. Note the **App ID** and **Client ID**.
2. **Generate a new client secret** and copy it.
3. **Generate a private key**. A `.pem` file downloads.
4. **Install App** on your account, choosing *Only select repositories*, and
   pick each repository whose Discussions will hold comments.

> This app replaces the public giscus app. Your content repositories need
> **your** app installed, not github.com/apps/giscus.

## 3. Prepare the secret values

Base64-encode the private key so it fits in one console field:

```sh
base64 -w0 your-app.YYYY-MM-DD.private-key.pem   # Linux
base64 -i  your-app.YYYY-MM-DD.private-key.pem   # macOS
```

Generate an encryption password (used to encrypt the OAuth session sent to
the browser):

```sh
openssl rand -hex 32
```

## 4. Create the Amplify app

1. In the AWS console, open **AWS Amplify → Create new app**.
2. Choose **GitHub**, authorize AWS Amplify, and select this repository and
   the `main` branch.
3. Amplify detects `amplify.yml` and Next.js. Leave the build settings as
   they are.
4. Under **Advanced settings → Environment variables**, add:

| Variable | Required | Value |
| --- | --- | --- |
| `GITHUB_APP_ID` | yes | App ID from step 2 |
| `GITHUB_CLIENT_ID` | yes | Client ID from step 2 |
| `GITHUB_CLIENT_SECRET` | yes | Client secret from step 2 |
| `GITHUB_PRIVATE_KEY_BASE64` | yes | Base64 output from step 3 |
| `ENCRYPTION_PASSWORD` | yes | Random hex from step 3 |
| `NEXT_PUBLIC_GISCUS_APP_HOST` | yes | `https://YOUR-GISCUS-HOST` (no trailing slash) |
| `ORIGINS` | recommended | JSON list of sites allowed to call the API, e.g. `["https://tspauld98.github.io"]` |
| `ORIGINS_REGEX` | optional | JSON list of origin regexes, e.g. `["http://localhost:[0-9]+"]` for local testing |
| `NEXT_PUBLIC_DEMO_REPO` | optional | `owner/repo` shown in the live demo on your instance's home page |
| `NEXT_PUBLIC_DEMO_REPO_ID` | optional | Repo ID for the demo |
| `NEXT_PUBLIC_DEMO_CATEGORY_ID` | optional | Category ID for the demo |

   Values can't contain single quotes or line breaks. The build stops with a
   clear error if a required variable is missing.

   Supabase and Valkey (`SUPABASE_*`, `VALKEY_*`) are only for caching GitHub
   installation tokens. You don't need them at documentation-site traffic.

5. **Save and deploy.** The first build takes a few minutes.
6. Open the Amplify URL. You should see the giscus home page served from your
   instance.

If you used the Amplify default domain in step 1, now update the GitHub App's
Homepage and Callback URLs and `NEXT_PUBLIC_GISCUS_APP_HOST`, then
**Redeploy this version**.

## 5. Add a custom domain (optional)

1. In the Amplify app, open **Hosting → Custom domains → Add domain**.
2. If the domain is in Route 53, Amplify creates the records. Otherwise, add
   the CNAME records it shows at your DNS provider.
3. Amplify issues and renews the TLS certificate.
4. Make sure the GitHub App URLs and `NEXT_PUBLIC_GISCUS_APP_HOST` use the
   custom domain, and redeploy.

## 6. Set up each content repository

For each repository that will store comments:

1. **Settings → General → Features → Discussions:** enable.
2. Create a Discussion category for comments. *Announcements*-type categories
   let only maintainers start threads, which keeps the category tidy.
3. Make sure your GitHub App from step 2 is installed on the repository.
4. Optionally restrict which sites may embed its comments by adding
   `giscus.json` at the repository root:

   ```json
   {
     "origins": ["https://tspauld98.github.io"]
   }
   ```

5. Open `https://YOUR-GISCUS-HOST`, enter the repository in the configuration
   form, and copy the generated `data-repo-id` and `data-category-id`. Its
   script tag will point at `https://YOUR-GISCUS-HOST/client.js`.

## 7. Keep it up to date

On GitHub, open this fork and click **Sync fork → Update branch**. Amplify
rebuilds and deploys automatically. Because this fork only adds files, syncs
shouldn't conflict. If upstream ever changes `.gitignore` near the env-file
lines, resolve that one line.

## Troubleshooting

- **Build fails at `write-env.sh`:** the message names the missing or invalid
  variable.
- **"Cannot use giscus on this repository":** your GitHub App isn't installed
  on that repository, or Discussions is off.
- **Sign-in redirects to an error:** the GitHub App callback URL doesn't
  exactly match `https://YOUR-GISCUS-HOST/api/oauth/authorized`.
- **Widget won't load in your site:** check the repository's `giscus.json`
  origins and the `ORIGINS` variable include your site's origin (scheme +
  host, no path).
- **Browser console says `client.js` was blocked by CORS:** check that
  `customHttp.yml` is at the repository root, or that **Hosting → Custom
  headers** in the Amplify console has the same rules. Console settings
  override the file.
- **Server errors:** Amplify sends server logs to CloudWatch. Open
  **Hosting → Monitoring** in the Amplify app for links.

## Cost

Amplify charges per build minute, data transfer and server-side request
duration. A comments widget on a documentation site usually stays within or
near the free tier. Check the
[Amplify pricing page](https://aws.amazon.com/amplify/pricing/) for current
rates.
