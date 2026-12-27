# SPDX-FileCopyrightText: © 2026 Nfrastack <code@nfrastack.com>
#
# SPDX-License-Identifier: MIT

ARG \
    BASE_IMAGE

FROM ${BASE_IMAGE}

LABEL \
        org.opencontainers.image.title="Bulwark" \
        org.opencontainers.image.description="Webmail Client" \
        org.opencontainers.image.url="https://hub.docker.com/r/nfrastack/bulwark" \
        org.opencontainers.image.documentation="https://github.com/nfrastack/container-bulwark/blob/main/README.md" \
        org.opencontainers.image.source="https://github.com/nfrastack/container-bulwark.git" \
        org.opencontainers.image.authors="Nfrastack <code@nfrastack.com>" \
        org.opencontainers.image.vendor="Nfrastack <https://www.nfrastack.com>" \
        org.opencontainers.image.licenses="MIT"

ARG \
    BULWARK_VERSION="1.26.4" \
    BULWARK_REPO_URL="https://github.com/bulwarkmail/webmail" \
    BULWARK_RELAY_VERSION="main" \
    BULWARK_RELAY_REPO_URL="https://github.com/bulwarkmail/relay" \
    GIT_COMMIT="unknown" \
    NEXT_PUBLIC_BASE_PATH="" \
    NEXT_PUBLIC_DEFAULT_LOCALE="" \
    BUILD_HEAP_MB="4096"

COPY CHANGELOG.md LICENSE README.md build-rules /usr/src/container/
COPY build-assets /build-assets

ENV \
    IMAGE_NAME="nfrastack/bulwark" \
    IMAGE_REPO_URL="https://github.com/nfrastack/container-bulwark/"

RUN echo "" && \
    set -a && \
    eval "$(nfx info)" && \
    BULWARK_BUILD_DEPS_ALPINE=" \
                                git \
                             " && \
    BULWARK_RUN_DEPS_ALPINE=" \
                             " && \
    BULWARK_BUILD_DEPS_DEBIAN=" \
                                git \
                             " && \
    BULWARK_RUN_DEPS_DEBIAN=" \
                             " && \
    nfx build log image && \
    \
    nfx user add --uid 2525 --gid 2525 --group bulwark --no-home --shell /sbin/nologin bulwark && \
    nfx user add --uid 2526 --gid 2526 --group relay --no-home --shell /sbin/nologin relay && \
    nfx package update && \
    nfx package upgrade && \
    nfx package install \
                        BULWARK_BUILD_DEPS \
                        BULWARK_RUN_DEPS \
                        && \
    nfx package build node nodepkg && \
    \
    nfx build repo clone "${BULWARK_REPO_URL}" "${BULWARK_VERSION}" /usr/src/bulwark && \
    cd /usr/src/bulwark && \
    nfx build assets src /build-assets/bulwark/src /usr/src/bulwark && \
    nfx build assets scripts /build-assets/bulwark/scripts && \
    export NEXT_TELEMETRY_DISABLED=1 && \
    export GIT_COMMIT="${GIT_COMMIT}" && \
    export NEXT_PUBLIC_BASE_PATH="${NEXT_PUBLIC_BASE_PATH}" && \
    export NEXT_PUBLIC_DEFAULT_LOCALE="${NEXT_PUBLIC_DEFAULT_LOCALE}" && \
    SENTRYCLI_SKIP_DOWNLOAD=1 npm ci && \
    rm -rf "app/api/dev-jmap" && \
    find . -path ./node_modules -prune -o \
        \( -name __tests__ -o -name "*.test.ts" -o -name "*.test.tsx" \) \
        -prune -exec rm -rf {} + && \
    node scripts/build-pst-worker.mjs && \
    node scripts/build-store-worker.mjs && \
    node scripts/build-plugin-sandbox.mjs && \
    NODE_OPTIONS="--max-old-space-size=${BUILD_HEAP_MB} ${NODE_OPTIONS}" npx next build --webpack && \
    node scripts/standalone-guard.mjs && \
    mkdir -p /app && \
    cp -aR public /app/ && \
    cp -aR .next/standalone/. /app/ && \
    mkdir -p /app/.next && \
    cp -aR .next/static /app/.next/static && \
    echo "${BULWARK_VERSION}" > /app/.bulwark-version && \
    mkdir -p /container/data/bulwark && \
    cp -a .env.example /container/data/bulwark/env.example && \
    chown -R bulwark:bulwark /app && \
    export CI=true && \
    NODE_OPTIONS="--max-old-space-size=${BUILD_HEAP_MB} ${NODE_OPTIONS}" LITE_TARGET=static npm run build:lite && \
    mkdir -p /www/html && \
    cp -aR out/. /www/html/ && \
    rm -f /www/html/config.json && \
    echo "${BULWARK_VERSION}" > /www/html/.bulwark-version && \
    chown -R nginx:www-data /www/html && \
    nfx build log add "Bulwark Webmail" "${BULWARK_VERSION}" "${BULWARK_REPO_URL}" && \
    \
    nfx build repo clone "${BULWARK_RELAY_REPO_URL}" "${BULWARK_RELAY_VERSION}" /usr/src/relay && \
    cd /usr/src/relay && \
    nfx build assets src /build-assets/relay/src /usr/src/relay && \
    nfx build assets scripts /build-assets/relay/scripts && \
    RELAY_RESOLVED="$(git -C /usr/src/relay describe --tags --always 2>/dev/null || git -C /usr/src/relay rev-parse --short HEAD 2>/dev/null || echo "${BULWARK_RELAY_VERSION}")" && \
    echo "relay ${BULWARK_RELAY_VERSION} built from ${RELAY_RESOLVED}" && \
    npm ci --no-audit --no-fund && \
    npx tsc && \
    mkdir -p /opt/relay && \
    cp -aR dist package.json package-lock.json /opt/relay/ && \
    cd /opt/relay && \
    npm ci --omit=dev --no-audit --no-fund && \
    npm cache clean --force && \
    echo "${RELAY_RESOLVED}" > /opt/relay/.relay-version && \
    chown -R relay:relay /opt/relay && \
    nfx build log add "Bulwark Relay" "${RELAY_RESOLVED}" "${BULWARK_RELAY_REPO_URL}" && \
    \
    nfx package remove \
                    BULWARK_BUILD_DEPS \
                    && \
    nfx package cleanup && \
    nfx build sbom snapshot

COPY rootfs /
