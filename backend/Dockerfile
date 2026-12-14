# Contexto de build: la raíz del repo (los mocks traen su backend en modules_mock/*/backend).
# Lo que entra al contexto lo limita backend/Dockerfile.dockerignore.
FROM node:24-alpine AS build
WORKDIR /repo/backend
COPY backend/package.json backend/package-lock.json ./
RUN npm ci
COPY backend/tsconfig.json ./
COPY backend/core ./core
COPY backend/modules ./modules
COPY modules_mock /repo/modules_mock
RUN npm run build && npm prune --omit=dev

FROM node:24-alpine
ENV NODE_ENV=production
WORKDIR /repo/backend
COPY --from=build /repo/backend/node_modules ./node_modules
COPY --from=build /repo/backend/dist ./dist
COPY backend/package.json ./
# Las migraciones SQL se leen desde el disco en tiempo de ejecución.
COPY backend/core/migrations ./core/migrations
COPY backend/modules ./modules
COPY modules_mock /repo/modules_mock
RUN mkdir -p /data && chown node:node /data
USER node
EXPOSE 3000
CMD ["node", "dist/backend/core/src/server.js"]
