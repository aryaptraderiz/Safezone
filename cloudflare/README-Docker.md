# SafeBot local deployment with Docker

The production SafeBot remains deployed as a Cloudflare Worker. Docker provides
a reproducible local development environment using the pinned Node.js and
Wrangler versions below; it does not replace or deploy the production Worker.

## Requirements

- Docker Desktop with the WSL 2 backend enabled.
- A Groq API key for requests that reach the AI provider.
- A Firebase ID token for an authenticated chat request.

Authenticated chat requests call Groq and may consume its API quota. The
unauthenticated 401 check does not call the AI provider.

## Start locally

1. Copy `.dev.vars.example` to `.dev.vars` in this directory.
2. Replace the example value with your Groq API key. Keep `.dev.vars` private;
   it is excluded from Git and from the Docker build context.
3. From this directory, run:

   ```sh
   docker compose up --build
   ```

4. The local Worker listens at `http://localhost:8787`.
5. In Postman, duplicate the valid SafeBot chat request, change its URL to
   `http://localhost:8787/`, retain `Authorization: Bearer <Firebase ID token>`,
   and send the same JSON body. A request without a token should return HTTP 401.

Stop the local service with `Ctrl+C`, or run `docker compose down` from this
directory.

## Reproducibility notes

- Runtime image: `node:22.19.0-alpine`.
- Worker CLI: `wrangler@4.173.1`.
- Worker source and bindings are read from `wrangler.toml` and `src/worker.js`.
- The Firebase project ID and rate-limit bindings follow the Wrangler
  configuration. The Groq key is supplied locally through `.dev.vars`.
- The container is for local development. Production builds and serves the
  Worker on Cloudflare; no long-running Docker host is required there.
- The Flutter application continues to use Firebase, Cloudinary, Mapbox, and
  Cloudflare services directly as configured in the app.

## Publish the Swagger catalog online

The repository is hosted on GitHub. The workflow at
`.github/workflows/publish-api-docs.yml` copies this folder's `index.html` and
`openapi.yaml` to GitHub Pages when documentation changes reach `main`.
In repository **Settings → Pages**, set **Build and deployment → Source** to
**GitHub Actions**. After the first successful workflow run, the catalog is
available at `https://aryaptraderiz.github.io/Safezone/api/`.
