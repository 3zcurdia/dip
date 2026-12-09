# README

This README would normally document whatever steps are necessary to get the
application up and running.

Things you may want to cover:

* Ruby version

* System dependencies

* Configuration

* Database creation

* Database initialization

* How to run the test suite

* Services (job queues, cache servers, search engines, etc.)

* Deployment instructions

* ...

## Deploy with Portainer / Docker Compose

The production image is built and published from `main` to GitHub Container
Registry as `ghcr.io/3zcurdia/dip:main`. Every successful build also publishes
`:latest` and a commit-pinned `:sha-<commit>` tag (useful for rollbacks).

The scraper runs in its own container, published as
`ghcr.io/3zcurdia/dip-nojx:main` (the `nojx/` directory wraps the published
`ghcr.io/3zcurdia/nojx` image in a small HTTP server). Both images are
multi-architecture (`linux/amd64` and `linux/arm64`), so Docker selects the
right one for the host. Both containers must run on the same Docker network;
the app reaches the scraper at `http://nojx:3000`.

### Portainer

1. Go to **Stacks → Add stack → Web editor** and name the stack (e.g. `dip`).
2. Paste the compose definition below.
3. Under **Environment variables**, add `RAILS_MASTER_KEY` with the value of
   `config/master.key` from a checkout of this repo.
4. Deploy the stack. The app is served on host port `3000`, and the SQLite
   databases and Active Storage files persist in the `dip_storage` volume.
5. If a GHCR package is ever switched from public to private, add `ghcr.io`
   under **Registries** with a username and a token that has `read:packages`.

```yaml
services:
  dip:
    image: ghcr.io/3zcurdia/dip:main
    restart: unless-stopped
    ports:
      - "3000:80"                    # Thruster listens on port 80 in-container
    environment:
      RAILS_MASTER_KEY: ${RAILS_MASTER_KEY:?Set RAILS_MASTER_KEY to the value of config/master.key}
      SOLID_QUEUE_IN_PUMA: "true"    # jobs run inside Puma; single app container
      NOJX_URL: http://nojx:3000
    volumes:
      - dip_storage:/rails/storage   # primary + cache/queue/cable DBs, uploads
    depends_on:
      nojx:
        condition: service_healthy
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost/up"]
      interval: 30s
      timeout: 5s
      retries: 5
      start_period: 10s

  nojx:
    image: ghcr.io/3zcurdia/dip-nojx:main
    restart: unless-stopped
    healthcheck:
      test: ["CMD", "node", "-e", "fetch('http://127.0.0.1:3000/health').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"]
      interval: 30s
      timeout: 5s
      retries: 5
      start_period: 10s

volumes:
  dip_storage:
```

The container entrypoint runs `db:prepare` on boot, so a fresh stack creates
and migrates its databases automatically.

- **Update:** **Stacks → dip → Pull and redeploy** to pull the latest `:main` image.
- **Rollback:** change `image:` to a previously published `:sha-<commit>` tag and redeploy.
- Change the host side of the `ports:` mapping if port `3000` is already in use.

### Local Docker Compose

Save the YAML above as `compose.yaml` anywhere, put
`RAILS_MASTER_KEY=<value of config/master.key>` in a `.env` file next to it,
then run `docker compose up -d`. Verify with `curl http://localhost:3000/up`.
