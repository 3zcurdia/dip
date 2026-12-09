# HTTP wrapper around the published nojx image's CLI. The base image carries
# Chrome/Chromium (default engine) plus Lightpanda; set NOJX_FAST=1 to use
# Lightpanda. NOJX_IMAGE can override the base for local multi-arch testing.
ARG NOJX_IMAGE=ghcr.io/3zcurdia/nojx:latest
FROM ${NOJX_IMAGE}

USER root
COPY server.js /app/server.js
RUN chown node:node /app/server.js
USER node

# The base image's ENTRYPOINT runs the CLI; this image runs the HTTP server.
ENTRYPOINT []
EXPOSE 3000
CMD ["node", "/app/server.js"]
