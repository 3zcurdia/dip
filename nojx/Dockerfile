# HTTP wrapper around the published nojx image' CLI. The base image carries
# Chrome (default engine) plus Lightpanda; set NOJX_FAST=1 to use Lightpanda.
FROM ghcr.io/3zcurdia/nojx:latest

USER root
COPY server.js /app/server.js
RUN chown node:node /app/server.js
USER node

# The base image's ENTRYPOINT runs the CLI; this image runs the HTTP server.
ENTRYPOINT []
EXPOSE 3000
CMD ["node", "/app/server.js"]
