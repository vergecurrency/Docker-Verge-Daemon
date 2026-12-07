#!/bin/sh
# Run inside the runtime image with a disposable /coin/home and no network.
set -eu

test "$(id -u)" -ne 0

raw_tx="$(verge-tx -create)"
verge-tx -json "$raw_tx"
verge-tx -txid "$raw_tx"

verged -datadir=/coin/home -regtest -without-tor -connect=0 \
    -listen=0 -dnsseed=0 -smsg=1 -staking=0 -printtoconsole \
    >/tmp/verged-smoke.log 2>&1 &
daemon_pid=$!

cleanup() {
    result=$?
    trap - EXIT
    if [ "$result" -ne 0 ]; then
        tail -n 100 /tmp/verged-smoke.log
    fi
    if kill -0 "$daemon_pid" 2>/dev/null; then
        kill -TERM "$daemon_pid"
        wait "$daemon_pid" || true
    fi
    exit "$result"
}
trap cleanup EXIT

rpc() {
    verge-cli -datadir=/coin/home -regtest "$@"
}

attempt=0
until rpc getblockchaininfo >/tmp/blockchain.json 2>/tmp/rpc-error; do
    if ! kill -0 "$daemon_pid" 2>/dev/null; then
        cat /tmp/rpc-error
        exit 1
    fi
    attempt=$((attempt + 1))
    if [ "$attempt" -ge 60 ]; then
        cat /tmp/rpc-error
        exit 1
    fi
    sleep 1
done

cat /tmp/blockchain.json
rpc getnetworkinfo
rpc getwalletinfo
rpc getposinfo
rpc getstakinginfo
rpc listbonds

# A successful build must have usable ML-DSA-44, not just loadable libraries.
rpc getpqinfo >/tmp/pq-info.json
cat /tmp/pq-info.json
grep -Eq '"backend_available"[[:space:]]*:[[:space:]]*true' /tmp/pq-info.json
pq_address="$(rpc getnewpqaddress docker-smoke)"
case "$pq_address" in
    vergeqxreg1*) ;;
    *) echo "Unexpected PQ address: $pq_address" >&2; exit 1 ;;
esac
rpc validateaddress "$pq_address" >/tmp/pq-address.json
grep -Eq '"isvalid"[[:space:]]*:[[:space:]]*true' /tmp/pq-address.json

# Messaging key creation also exercises the ML-KEM-768 backend.
rpc smsgnewaddress docker-smoke >/tmp/chatkey.json
grep -Eq '"chatkey"[[:space:]]*:[[:space:]]*"QXchat1' /tmp/chatkey.json
rpc backupwallet /coin/home/smoke-wallet-backup.dat
test -s /coin/home/smoke-wallet-backup.dat

rpc stop
wait "$daemon_pid"
trap - EXIT
printf 'Headless RPC, PQ payment/messaging keys, wallet backup, and clean shutdown passed.\n'
