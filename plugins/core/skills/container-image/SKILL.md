---
name: container-image
description: Conventions for the project's Dockerfile and .dockerignore, so the factory's release workflow (release-node.yml) can build and push the image to GHCR. Use when creating, changing or reviewing a Dockerfile or .dockerignore, or when an issue asks to containerize or release the app.
---

# Container image

The release workflow builds `./Dockerfile` from the repository root and pushes it to `ghcr.io/<owner>/<repo>:<commit-sha>`. It runs on Kubernetes (k3s), so the image must start without extra arguments.

## Rules

- Multi-stage build: dependencies, build, runtime. Only the runtime stage ends up in the image.
- Base image: the official `node` image with the major version from `.nvmrc`, `-slim` variant (glibc, small). Pin the major version, not `latest`.
- pnpm: version from `package.json` `packageManager`, via `corepack enable`. Install with `pnpm install --frozen-lockfile`.
- Copy the manifests (`package.json`, `pnpm-lock.yaml`, `pnpm-workspace.yaml` if present) before the source, so the dependency layer is cached.
- Runtime runs as the non-root user `node`, never as root.
- Listen on `0.0.0.0` and port 3000 (`ENV HOSTNAME=0.0.0.0 PORT=3000`, `EXPOSE 3000`).
- `ENV NODE_ENV=production` and `NEXT_TELEMETRY_DISABLED=1` in build and runtime.
- No secrets in the image: no `.env` files, no tokens as `ARG` or `ENV`. Runtime configuration comes from environment variables set by the cluster.
- No `HEALTHCHECK`: Kubernetes uses its own probes.

## Next.js

Requires `output: "standalone"` in `next.config.ts`. The runtime stage copies only:

- `.next/standalone` to `./`
- `.next/static` to `./.next/static`
- `public` to `./public`

and starts with `node server.js`. Reference:

```dockerfile
FROM node:24-slim AS base
ENV NEXT_TELEMETRY_DISABLED=1
RUN corepack enable
WORKDIR /app

FROM base AS deps
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
RUN pnpm install --frozen-lockfile

FROM base AS build
ENV NODE_ENV=production
COPY --from=deps /app/node_modules ./node_modules
COPY . .
# public/ may be missing: git does not track empty folders
RUN mkdir -p public && pnpm build

FROM node:24-slim AS runtime
ENV NODE_ENV=production NEXT_TELEMETRY_DISABLED=1 HOSTNAME=0.0.0.0 PORT=3000
WORKDIR /app
COPY --from=build --chown=node:node /app/public ./public
COPY --from=build --chown=node:node /app/.next/standalone ./
COPY --from=build --chown=node:node /app/.next/static ./.next/static
USER node
EXPOSE 3000
CMD ["node", "server.js"]
```

## .dockerignore

Always present. At least: `.git`, `node_modules`, `.next`, `coverage`, `.env`, `.env.*` (but not `.env.example`), `*.pem`, `.claude`, `Dockerfile`, `.dockerignore`.

## Check

Before committing, build from a clean checkout, not the working tree (untracked or empty folders exist only locally): `git clone . /tmp/app && docker build -t app /tmp/app` succeeds, and `docker run --rm -p 3000:3000 app` serves the start page.
