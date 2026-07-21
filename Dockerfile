# syntax=docker/dockerfile:1.7

ARG UBUNTU_VERSION=24.04

FROM ubuntu:${UBUNTU_VERSION} AS builder

ARG VERGE_VERSION=v26.7
ARG DEBIAN_FRONTEND=noninteractive

WORKDIR /opt/verge

# The headless build uses Verge's depends system, matching the Ubuntu 24.04
# upstream workflow while omitting the large Qt dependency tree.
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    apt-get update && \
    apt-get install -y --no-install-recommends \
        automake \
        binutils \
        bsdmainutils \
        build-essential \
        ca-certificates \
        cmake \
        curl \
        git \
        gperf \
        libtool \
        patch \
        pkg-config \
        python3 \
        zlib1g-dev && \
    git clone --branch "${VERGE_VERSION}" --depth 1 \
        https://github.com/vergecurrency/verge.git .

RUN --mount=type=cache,target=/opt/verge/depends/sources,sharing=locked \
    make -C depends -j"$(nproc)" NO_QT=1

RUN set -eux; \
    host="$(depends/config.guess)"; \
    CONFIG_SITE="${PWD}/depends/${host}/share/config.site" ./autogen.sh; \
    CONFIG_SITE="${PWD}/depends/${host}/share/config.site" ./configure \
        --disable-bench \
        --disable-dependency-tracking \
        --disable-tests \
        --disable-werror \
        --with-gui=no; \
    make -j"$(nproc)"; \
    strip src/.libs/verged src/.libs/verge-cli src/.libs/verge-tx; \
    mkdir -p /opt/verge-bin; \
    cp src/.libs/verged src/.libs/verge-cli src/.libs/verge-tx /opt/verge-bin/

FROM ubuntu:${UBUNTU_VERSION} AS runtime

ARG DEBIAN_FRONTEND=noninteractive
ARG VERGE_VERSION=v26.7
ARG VERGE_UID=1000
ARG VERGE_GID=1000

LABEL org.opencontainers.image.title="Verge Core headless" \
      org.opencontainers.image.description="verged, verge-cli, and verge-tx on Ubuntu 24.04" \
      org.opencontainers.image.source="https://github.com/vergecurrency/Docker-Verge-Daemon" \
      org.opencontainers.image.version="${VERGE_VERSION}"

RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    apt-get update && \
    apt-get install -y --no-install-recommends ca-certificates zlib1g && \
    if ! getent group "${VERGE_GID}" >/dev/null; then \
        groupadd --gid "${VERGE_GID}" verge; \
    fi && \
    if ! getent passwd "${VERGE_UID}" >/dev/null; then \
        useradd --uid "${VERGE_UID}" --gid "${VERGE_GID}" \
            --home-dir /coin/home --no-create-home verge; \
    fi && \
    install -d -o "${VERGE_UID}" -g "${VERGE_GID}" /coin/home

COPY --from=builder /opt/verge-bin/ /usr/local/bin/

ENV HOME=/coin/home
WORKDIR /coin/home

VOLUME ["/coin/home"]
EXPOSE 21102 20102

USER ${VERGE_UID}:${VERGE_GID}

HEALTHCHECK --interval=30s --timeout=10s --start-period=2m --retries=3 \
    CMD ["verge-cli", "-datadir=/coin/home", "getblockchaininfo"]

CMD ["verged", "-datadir=/coin/home", "-printtoconsole"]
