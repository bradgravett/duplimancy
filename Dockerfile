# syntax=docker/dockerfile:1
# Built in GitHub Actions, never on the droplet (512 MB RAM).

FROM node:22-alpine AS build
WORKDIR /src
RUN corepack enable
# Manifests first so the install layer caches across source-only changes.
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml tsconfig.base.json ./
COPY apps/api/package.json apps/api/
COPY apps/web/package.json apps/web/
COPY packages/shared/package.json packages/shared/
COPY packages/anhelo/package.json packages/anhelo/
RUN pnpm install --frozen-lockfile
COPY . .
RUN pnpm --filter @duplimancy/api --filter @duplimancy/web build

FROM node:22-alpine
ENV NODE_ENV=production \
    HOST=0.0.0.0 \
    PORT=3000 \
    STATIC_DIR=/app/public
WORKDIR /app
# esbuild bundles the API's dependencies, so there is no node_modules here.
COPY --from=build /src/apps/api/dist ./dist
COPY --from=build /src/apps/api/migrations ./migrations
COPY --from=build /src/apps/web/dist ./public
USER node
EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=3s --start-period=20s \
  CMD wget -qO- http://127.0.0.1:3000/api/health >/dev/null || exit 1
# Migrations are idempotent and run on every start; keep V8 well under the droplet's RAM.
CMD ["sh", "-c", "node dist/migrate.js && exec node --max-old-space-size=160 dist/server.js"]
