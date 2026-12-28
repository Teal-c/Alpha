# Alpha accounts: one image, one service, no dependency. Node runs the TypeScript as it is.
FROM node:26-trixie-slim AS code
WORKDIR /app
COPY package.json ./
COPY src src
COPY web web

# ---- tests, on Linux, as a non-root user ---------------------------------------------------------
FROM code AS test
COPY test test
USER node
RUN npm test && touch /tmp/ok

# ---- runtime -------------------------------------------------------------------------------------
FROM code AS runtime
# Makes the tests part of every build.
COPY --from=test /tmp/ok /tmp/tests-ok
ENV NODE_ENV=production ALPHA_DATA_PATH=/data
RUN chmod -R a+rX /app && mkdir -p /data && chown node:node /data
USER node
EXPOSE 3000
CMD ["node", "src/main.ts"]
