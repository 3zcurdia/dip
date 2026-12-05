# syntax=docker/dockerfile:1
# check=error=true

# This Dockerfile is designed for production, not development. Use with Kamal or build'n'run by hand:
# docker build -t dip .
# docker run -d -p 80:80 -e RAILS_MASTER_KEY=<value from config/master.key> --name dip dip

# For a containerized dev environment, see Dev Containers: https://guides.rubyonrails.org/getting_started_with_devcontainer.html

# Make sure RUBY_VERSION matches the Ruby version in .ruby-version
ARG RUBY_VERSION=4.0.10
FROM docker.io/library/ruby:$RUBY_VERSION-slim AS base

# Rails app lives here
WORKDIR /rails

# Install base packages
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y curl libjemalloc2 libvips sqlite3 ca-certificates fonts-liberation libasound2 libatk-bridge2.0-0 libatk1.0-0 libcairo2 libcups2 libdbus-1-3 libdrm2 libexpat1 libgbm1 libglib2.0-0 libnspr4 libnss3 libpango-1.0-0 libx11-6 libxcb1 libxcomposite1 libxdamage1 libxext6 libxfixes3 libxkbcommon0 libxrandr2 libatspi2.0-0 && \
    ln -s /usr/lib/$(uname -m)-linux-gnu/libjemalloc.so.2 /usr/local/lib/libjemalloc.so && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

# Set production environment variables and enable jemalloc for reduced memory usage and latency.
ENV RAILS_ENV="production" \
    BUNDLE_DEPLOYMENT="1" \
    BUNDLE_PATH="/usr/local/bundle" \
    BUNDLE_WITHOUT="development" \
    LD_PRELOAD="/usr/local/lib/libjemalloc.so"

# `chrome-headless-shell` (what nojx 0.2.1 launches via `headless: "shell"`)
# is installed here at build time; the runtime `rails` user reads the same path.
ENV PUPPETEER_CACHE_DIR=/opt/puppeteer-cache

# Throw-away build stage to reduce size of final image
FROM base AS build

# Install packages needed to build gems and node modules
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y build-essential git libvips libyaml-dev node-gyp pkg-config python-is-python3 unzip && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives

# Install Node: the Tailwind CSS build and the `nojx` scraper (Puppeteer) need it.
# Application JavaScript is served by importmap and has no build step.
ARG NODE_VERSION=26.10.0
ARG YARN_VERSION=1.22.22
ENV PATH=/usr/local/node/bin:$PATH
RUN curl -sL https://github.com/nodenv/node-build/archive/master.tar.gz | tar xz -C /tmp/ && \
    /tmp/node-build-master/bin/node-build "${NODE_VERSION}" /usr/local/node && \
    npm install -g yarn@$YARN_VERSION && \
    rm -rf /tmp/node-build-master

# Install application gems
COPY vendor/* ./vendor/
COPY Gemfile Gemfile.lock ./

RUN bundle install && \
    rm -rf ~/.bundle/ "${BUNDLE_PATH}"/ruby/*/cache "${BUNDLE_PATH}"/ruby/*/bundler/gems/*/.git && \
    # -j 1 disable parallel compilation to avoid a QEMU bug: https://github.com/rails/bootsnap/issues/495
    bundle exec bootsnap precompile -j 1 --gemfile

# Install node modules (Tailwind CLI, nojx). Skip Puppeteer's default full-Chrome
# download and install only the lighter chrome-headless-shell (what nojx 0.2.1
# launches via `headless: "shell"`). Its revision is derived from the installed
# puppeteer-core so it tracks future puppeteer bumps automatically.
COPY package.json yarn.lock ./
RUN PUPPETEER_SKIP_DOWNLOAD=true yarn install --immutable && \
    SHELL_REVISION=$(node -e "import('puppeteer-core/internal/revisions.js').then(m=>console.log(m.PUPPETEER_REVISIONS['chrome-headless-shell']))") && \
    npx --yes @puppeteer/browsers install "chrome-headless-shell@${SHELL_REVISION}" --path /opt/puppeteer-cache

# Copy application code
COPY . .

# Precompile bootsnap code for faster boot times.
# -j 1 disable parallel compilation to avoid a QEMU bug: https://github.com/rails/bootsnap/issues/495
RUN bundle exec bootsnap precompile -j 1 app/ lib/

# Precompiling assets (runs `yarn build:css` via cssbundling-rails) without requiring secret RAILS_MASTER_KEY
RUN SECRET_KEY_BASE_DUMMY=1 ./bin/rails assets:precompile


# Final stage for app image
FROM base

# Run and own only the runtime files as a non-root user for security
RUN groupadd --system --gid 1000 rails && \
    useradd rails --uid 1000 --gid 1000 --create-home --shell /bin/bash
USER 1000:1000

# Node + the Puppeteer browser cache, needed by `nojx` at runtime
COPY --chown=rails:rails --from=build /usr/local/node /usr/local/node
ENV PATH=/usr/local/node/bin:$PATH
COPY --chown=rails:rails --from=build /opt/puppeteer-cache /opt/puppeteer-cache

# Copy built artifacts: gems, application
COPY --chown=rails:rails --from=build "${BUNDLE_PATH}" "${BUNDLE_PATH}"
COPY --chown=rails:rails --from=build /rails /rails

# Entrypoint prepares the database.
ENTRYPOINT ["/rails/bin/docker-entrypoint"]

# Start server via Thruster by default, this can be overwritten at runtime
EXPOSE 80
CMD ["./bin/thrust", "./bin/rails", "server"]
