FROM node:26-alpine AS build

WORKDIR /app

# hadolint ignore=DL3018
RUN apk add --no-cache binutils \
    && cp /usr/local/bin/node /tmp/node \
    && strip /tmp/node

COPY package.json ./
RUN npm install --omit=dev --no-audit --no-fund && npm cache clean --force

COPY src ./src

FROM alpine:3.21

WORKDIR /app

# hadolint ignore=DL3018
RUN apk add --no-cache libatomic libstdc++ libgcc \
    && addgroup -g 1000 -S node \
    && adduser -u 1000 -S -G node node

COPY --from=build /tmp/node /usr/local/bin/node
COPY --from=build --chown=1000:1000 /app /app

USER 1000:1000

EXPOSE 3000

HEALTHCHECK --interval=10s --timeout=4s --start-period=10s --retries=5 \
  CMD ["node", "-e", "fetch('http://127.0.0.1:3000/health').then((r) => process.exit(r.ok ? 0 : 1)).catch(() => process.exit(1))"]

CMD ["node", "src/server.js"]
