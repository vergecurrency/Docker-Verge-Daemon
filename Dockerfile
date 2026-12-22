# syntax=docker/dockerfile:1.7

ARG UBUNTU_VERSION=24.04

FROM ubuntu:${UBUNTU_VERSION} AS builder

ARG DEBIAN_FRONTEND=noninteractive

WORKDIR /opt/verge

# The headless build uses Verge's depends system, matching the Ubuntu 24.04
# upstream workflow while omitting the large Qt dependency tree.
RUN --mount=type=cache,target=/var/cache/apt,sharing=locked \
    --mount=type=cache,target=/var/lib/apt/lists,sharing=locked \
    apt-get update && \
    apt-get install -y --no-install-recommends \
        autoconf \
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
        zlib1g-dev

ARG VERGE_VERSION=V27.1.1
ARG VERGE_REVISION

# The resolved commit invalidates this layer when an upstream tag is moved.
RUN set -eux; \
    git clone --branch "${VERGE_VERSION}" --depth 1 \
        https://github.com/vergecurrency/verge.git .; \
    if [ -n "${VERGE_REVISION}" ]; then \
        test "$(git rev-parse HEAD)" = "${VERGE_REVISION}"; \
    fi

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
    mkdir -p /opt/verge-bin /opt/verge-libs; \
    cp src/.libs/verged src/.libs/verge-cli src/.libs/verge-tx /opt/verge-bin/; \
    cp -a src/univalue/.libs/libunivalue.so* /opt/verge-libs/; \
    find "depends/${host}/lib" -maxdepth 1 \
        \( -type f -o -type l \) -name '*.so*' \
        -exec cp -a '{}' /opt/verge-libs/ \;; \
    for binary in /opt/verge-bin/*; do \
        LD_LIBRARY_PATH=/opt/verge-libs ldd "${binary}"; \
        if LD_LIBRARY_PATH=/opt/verge-libs ldd "${binary}" | grep -q 'not found'; then \
            echo "Unresolved shared library in ${binary}" >&2; \
            exit 1; \
        fi; \
    done

FROM ubuntu:${UBUNTU_VERSION} AS runtime

ARG DEBIAN_FRONTEND=noninteractive
ARG VERGE_VERSION=V27.1.1
ARG VERGE_REVISION
ARG VERGE_UID=1000
ARG VERGE_GID=1000

LABEL org.opencontainers.image.title="Verge Core headless" \
      org.opencontainers.image.description="verged, verge-cli, and verge-tx on Ubuntu 24.04" \
      org.opencontainers.image.source="https://github.com/vergecurrency/Docker-Verge-Daemon" \
      org.opencontainers.image.version="${VERGE_VERSION}" \
      org.vergecurrency.core.revision="${VERGE_REVISION}"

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
COPY --from=builder /opt/verge-libs/ /usr/local/lib/

RUN ldconfig

ENV HOME=/coin/home
WORKDIR /coin/home

VOLUME ["/coin/home"]
EXPOSE 21102 20102

USER ${VERGE_UID}:${VERGE_GID}

HEALTHCHECK --interval=30s --timeout=10s --start-period=2m --retries=3 \
    CMD ["verge-cli", "-datadir=/coin/home", "getblockchaininfo"]

# Keep Docker's main process alive even if a mounted config has daemon=1.
CMD ["verged", "-daemon=0", "-datadir=/coin/home", "-printtoconsole"]
