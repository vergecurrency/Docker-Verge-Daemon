#!/bin/sh
# Host-side regression: exercise the image's CMD with a conflicting config.
set -eu

image="${1:?Usage: foreground-smoke.sh IMAGE}"
container="$(docker create --network none --no-healthcheck "$image")"

cleanup() {
    result=$?
    trap - EXIT
    if [ "$result" -ne 0 ]; then
        docker logs "$container" >&2 || true
    fi
    docker rm -f -v "$container" >/dev/null || true
    exit "$result"
}
trap cleanup EXIT

# Seed only the disposable anonymous volume belonging to this test container.
docker run --rm --network none --volumes-from "$container" \
    --entrypoint sh "$image" -ec '
        printf "%s\n" daemon=1 without-tor=1 connect=0 listen=0 dnsseed=0 \
            > /coin/home/VERGE.conf
    '

# No command override: the Dockerfile CMD must keep verged in the foreground.
docker start "$container" >/dev/null
attempt=0
until docker exec "$container" verge-cli -datadir=/coin/home getblockchaininfo; do
    if [ "$(docker inspect --format '{{.State.Running}}' "$container")" != true ]; then
        echo 'The default command exited with daemon=1 in the config.' >&2
        exit 1
    fi
    attempt=$((attempt + 1))
    if [ "$attempt" -ge 60 ]; then
        echo 'Timed out waiting for foreground daemon RPC.' >&2
        exit 1
    fi
    sleep 1
done

test "$(docker inspect --format '{{.State.Running}}' "$container")" = true
docker exec "$container" sh -ec 'grep -qx daemon=1 /coin/home/VERGE.conf'
docker stop --time 30 "$container" >/dev/null
test "$(docker inspect --format '{{.State.ExitCode}}' "$container")" = 0
printf 'Default mainnet startup overrides daemon=1 without editing the config; clean shutdown passed.\n'
