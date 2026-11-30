FROM node:24-alpine

WORKDIR /app

COPY package.json ./
COPY server ./server
COPY index.html ./
COPY css ./css
COPY js ./js
COPY docs ./docs

RUN mkdir -p /app/data/evidence && chown -R node:node /app/data && chmod -R 700 /app/data

ENV NODE_ENV=production \
    PORT=3001 \
    HOST=0.0.0.0 \
    DATABASE_PATH=/app/data/noking.db \
    MCP_ROOMS_URL=https://leonid-mcp.duckdns.org

VOLUME ["/app/data"]

USER node

EXPOSE 3001

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD wget --no-verbose --tries=1 --spider http://127.0.0.1:3001/api/health || exit 1

CMD ["node", "server/index.mjs"]
