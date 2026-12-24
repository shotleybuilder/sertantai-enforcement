# Find eligible builder and runner images on Docker Hub. We use Ubuntu/Debian instead of
# Alpine to avoid DNS resolution issues in production.
#
# https://pkgs.org/ - resource for finding needed packages
# https://hub.docker.com/r/hexpm/elixir/tags - for Elixir/Erlang combos

ARG ELIXIR_VERSION=1.20.5
ARG OTP_VERSION=29.2.1
ARG DEBIAN_VERSION=bookworm-20261218-slim

ARG NODE_VERSION=26.15.1

ARG BUILDER_IMAGE="hexpm/elixir:${ELIXIR_VERSION}-erlang-${OTP_VERSION}-debian-${DEBIAN_VERSION}"
ARG RUNNER_IMAGE="debian:${DEBIAN_VERSION}"

# The admin SPA (split step 8a, admin-production-split.md §4.7): built only for
# ENFORCEMENT_ROLE=admin, then served by the admin Phoenix from
# priv/static/admin. The tenant image gets an empty directory; its frontend is
# the static tenant build that nginx serves.
FROM node:${NODE_VERSION}-bookworm-slim AS admin_spa
ARG ENFORCEMENT_ROLE
# $env/static/public values, fixed at build time. Same-origin API on the admin
# host, so PUBLIC_API_URL is empty. None of these is a secret.
ARG PUBLIC_API_URL=""
ARG PUBLIC_HUB_URL="https://sertantai.com"
ARG PUBLIC_HUB_API_URL="https://sertantai.com"
ARG PUBLIC_ENV="production"
ARG VITE_SENTRY_DSN=""
WORKDIR /frontend
COPY frontend/ ./
RUN mkdir -p build-admin && \
    if [ "$ENFORCEMENT_ROLE" = "admin" ]; then \
      npm ci --no-audit --no-fund && \
      npx svelte-kit sync && APP_ROLE=admin npx svelte-kit sync && \
      PUBLIC_API_URL="$PUBLIC_API_URL" PUBLIC_HUB_URL="$PUBLIC_HUB_URL" \
      PUBLIC_HUB_API_URL="$PUBLIC_HUB_API_URL" PUBLIC_ENV="$PUBLIC_ENV" \
      VITE_SENTRY_DSN="$VITE_SENTRY_DSN" npm run build:admin && \
      test -f build-admin/200.html; \
    fi

FROM ${BUILDER_IMAGE} AS builder

# install build dependencies
RUN apt-get update -y && apt-get install -y build-essential git nodejs npm \
    && apt-get clean && rm -f /var/lib/apt/lists/*_*

# prepare build dir
WORKDIR /app

# install hex + rebar
RUN mix local.hex --force && \
    mix local.rebar --force

# set build ENV
ENV MIX_ENV=prod

# Image role, fixed at compile time (docs-dev/architecture/admin-production-split.md
# §4.1): --build-arg ENFORCEMENT_ROLE=tenant|admin. No default: config/config.exs
# raises for a prod build without a valid role, so a forgotten arg fails the build.
ARG ENFORCEMENT_ROLE
ENV ENFORCEMENT_ROLE=${ENFORCEMENT_ROLE}

# install mix dependencies
COPY mix.exs mix.lock ./
RUN mix deps.get --only $MIX_ENV
RUN mkdir config

# copy compile-time config files before we compile dependencies
# to ensure any relevant config change will trigger the dependencies
# to be re-compiled.
COPY config/config.exs config/${MIX_ENV}.exs config/
RUN mix deps.compile

# Copy source code before compiling assets so Tailwind can scan templates
COPY lib lib

# Compile assets (now Tailwind can find the .heex files)
COPY assets assets
COPY priv priv
RUN mix assets.deploy

# The admin SPA (empty for the tenant image), after assets.deploy so phx.digest
# leaves it alone
COPY --from=admin_spa /frontend/build-admin priv/static/admin

# compile the release
RUN mix compile

# Changes to config/runtime.exs don't require recompiling the code
COPY config/runtime.exs config/

COPY rel rel
RUN mix release

# start a new build stage so that the final image will only contain
# the compiled release and other runtime necessities
FROM ${RUNNER_IMAGE}

# poppler-utils: pdftotext, for the CAA scraper's PDFs (28 MB without the recommends)
RUN apt-get update -y && \
  apt-get install -y libstdc++6 openssl libncurses5 locales curl \
  && apt-get install -y --no-install-recommends poppler-utils \
  && apt-get clean && rm -f /var/lib/apt/lists/*_*

# Set the locale
RUN sed -i '/en_US.UTF-8/s/^# //g' /etc/locale.gen && locale-gen

ENV LANG=en_US.UTF-8
ENV LANGUAGE=en_US:en
ENV LC_ALL=en_US.UTF-8

WORKDIR /app
RUN useradd --system --create-home --shell /bin/bash app && chown -R app /app

# Set production ENV
ENV MIX_ENV="prod"
ENV PHX_SERVER="true"

# The image carries the role it was compiled for (#46): config/runtime.exs reads
# it at boot (the admin gate's settings load only in the admin role) and refuses
# to boot if it disagrees with the compiled role.
ARG ENFORCEMENT_ROLE
ENV ENFORCEMENT_ROLE=${ENFORCEMENT_ROLE}

# Erlang VM settings (matching production values)
# These prevent memory allocation errors and tune the VM for container environments
ENV ERL_MAX_PORTS="1024"
ENV ERL_MAX_ETS_TABLES="64"

USER app

COPY --from=builder --chown=app:app /app/_build/prod/rel/ehs_enforcement ./

# Expose port 4002 for Phoenix
EXPOSE 4002

# Health check for container orchestration
HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
  CMD curl -f http://localhost:4002/health || exit 1

# Compose passes SENTRY_DSN="" when no DSN is set, and Sentry rejects "", so an
# empty one is unset (#25; the hub's devkit/errors).
CMD ["/bin/sh", "-c", "[ -n \"${SENTRY_DSN:-}\" ] || unset SENTRY_DSN; exec /app/bin/ehs_enforcement start"]
