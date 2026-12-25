![docker](https://raw.githubusercontent.com/vergecurrency/Docker-Verge-Daemon/master/docker.png)

[![Build and test Docker image](https://github.com/vergecurrency/Docker-Verge-Daemon/actions/workflows/dockerfile-build-test.yml/badge.svg)](https://github.com/vergecurrency/Docker-Verge-Daemon/actions/workflows/dockerfile-build-test.yml)

# Docker Verge Daemon

This image builds the headless [Verge Core v27.2 (VergeQX)](https://github.com/vergecurrency/verge/releases/tag/v27.2) applications on Ubuntu 24.04:

- `verged`
- `verge-cli`
- `verge-tx`

The wallet-enabled image includes the post-quantum payment, StealthPQ receiving-code, staking, and secure-messaging RPCs. It does not include `verge-qt` or Qt. The multi-stage build keeps compilers, source code, and build dependencies out of the runtime image.

## Changes in v27.2

- Post-quantum (PQ) addresses, including PQ multisig addresses, can now sign fixed-price Verginal NFT listings. Listing discovery and indexing still require a marketplace or indexer.
- Wallet recovery salvages Berkeley DB records into a separate database and verifies it before replacing the original. If recovery fails, the original stays in place; if it succeeds, a timestamped backup is kept.

Upstream marks v27.2 as a pre-release.

## Changes in v27.1.1

- StealthPQ introduces reusable receiving codes that derive a fresh PQ destination for each payment. Mainnet codes start with `vergespqmain` and are case-sensitive.
- New headless wallet RPCs include `getnewstealthpqcode`, `getstealthpqcode`, `liststealthpqcodes`, and `sendtostealthpqaddress`.
- Back up the complete wallet after each StealthPQ registration and before sharing the code. An older backup or recovery phrase does not recover newly generated scan material.
- Encrypted wallets need an unlock after each startup to catch up StealthPQ scanning. They can then be relocked and continue receiving during that session; spending still requires an unlock.

See [StealthPQ receiving codes](#stealthpq-receiving-codes) below for terminal usage and operational cautions. Mainnet activation heights are unchanged.

## Features carried forward from v27.1.0

- Post-quantum (PQ) receiving addresses and payments use ML-DSA-44. Mainnet PQ coin addresses start with `vergeqx1`.
- PQ proof of stake uses bonded XVG with Schnorr and ML-DSA-44 authentication. Producers receive transaction fees, with no new staking subsidy.
- Secure messaging uses ML-KEM-768 hybrid encryption and ML-DSA-44 authentication. The daemon requires explicit messaging opt-in.
- New operator RPCs include `getpqinfo`, `getposinfo`, `getposnetworkstats`, `getstakinginfo`, and `listbonds`.
- The source build uses upstream's pinned OpenSSL 4.0.3 with repository security patches, libevent 2.1.13, and bundled Tor 0.4.9.18. Ubuntu's system OpenSSL is not substituted for the PQ backend.

Mainnet activation is based on block height, not the date the container is installed:

| Mainnet height | Behavior |
| --- | --- |
| Below `9,759,120` | Legacy payments and proof of work; PQ address creation and bonding are not yet active. |
| `9,759,120` through `9,779,999` | PQ spending, bond creation, and PQ listing signatures become available; proof of work continues. |
| `9,780,000` onward | The network uses PQ proof of stake. |

Upgrade before the activation heights. Installing the release does not automatically move existing coins into PQ addresses. Back up the complete wallet after creating PQ payment or messaging keys; an older backup or HD seed alone does not recover subsequently generated PQ keys.

Verge Core v26 and earlier are incompatible with mainnet starting at `9,759,120`. Verge Core v27.1.0 and v27.1.1 also reject blocks containing the new PQ listing signatures. Upgrade those nodes to v27.2.

See the tagged upstream [operator overview](https://github.com/vergecurrency/verge/blob/v27.2/README.md), [RPC reference](https://github.com/vergecurrency/verge/blob/v27.2/RPC.md), and [consensus specification](https://github.com/vergecurrency/verge/blob/v27.2/doc/PQPoS-Consensus.md) for the complete changes.

## Build

```sh
git clone https://github.com/vergecurrency/Docker-Verge-Daemon.git
cd Docker-Verge-Daemon
docker build -t vergecurrency/verge:27.2 .
```

To select a source release explicitly, replace both version tags together:

```sh
docker build --build-arg VERGE_VERSION=v27.2 -t vergecurrency/verge:27.2 .
```

## Quick start

The Verge programs run inside Docker; they do not need to be installed on the host. Create a persistent data directory first:

```sh
mkdir -p "$HOME/.VERGE"
```

Optionally create `$HOME/.VERGE/VERGE.conf` for your node settings. For example, applications that need the full transaction index can use:

```ini
daemon=0
txindex=1
```

`docker exec` clients use the daemon's local RPC cookie, so a username/password and a published RPC port are not needed for this terminal workflow.

The image's default command explicitly passes `-daemon=0`. This keeps `verged` in the foreground even if an existing mounted `VERGE.conf` has `daemon=1`; the config file itself is not rewritten. `docker run -d` still runs the container in the background on the host.

Pull the published image and start `verged` in the background:

```sh
docker pull vergecurrency/verge:27.2

docker run -d \
  --name vergedaemon \
  --restart unless-stopped \
  -p 21102:21102 \
  -v "$HOME/.VERGE:/coin/home" \
  vergecurrency/verge:27.2
```

Follow startup and synchronization progress:

```sh
docker logs -f vergedaemon
```

Press `Ctrl+C` to stop following the log; the daemon continues running. Confirm that it is responding:

```sh
docker exec vergedaemon verge-cli -datadir=/coin/home getblockchaininfo
```

Initial synchronization can take time. A successful health check means RPC responds; check `initialblockdownload`, `blocks`, and `headers` to assess synchronization. A published release tag may take time to appear on Docker Hub while this repository's build runs; use the source build above if needed.

## Upgrading an existing container

Keep your existing data mount and `VERGE.conf`. With the old daemon still running, create a complete wallet backup in the persistent directory and copy it to a separate secure location:

```sh
docker exec vergedaemon verge-cli -datadir=/coin/home \
  backupwallet /coin/home/wallet-before-v27.2.dat
docker cp vergedaemon:/coin/home/wallet-before-v27.2.dat ./wallet-before-v27.2.dat
```

For multiple loaded wallets, add `-rpcwallet=<wallet-name>` and back up each wallet separately. A node started with `-disablewallet` does not need the wallet backup step. Preserve staking state in the data directory and do not run duplicate active copies of the same staking credentials.

Pull the replacement image, stop the old container cleanly, and remove only the container:

```sh
docker pull vergecurrency/verge:27.2
docker stop --time 120 vergedaemon
docker rm vergedaemon
```

Run the Quick start `docker run` command again with the same data mount, ports, and any custom options. `docker start` on the old container does not upgrade its image. Do not delete the data directory or wallet backups. After starting, check:

```sh
docker exec vergedaemon verge-cli -datadir=/coin/home -version
docker exec vergedaemon verge-cli -datadir=/coin/home getblockchaininfo
docker exec vergedaemon verge-cli -datadir=/coin/home getpqinfo
```

The source release uses the case-sensitive tag `v27.2`; the Docker Hub image tag is `27.2`.

## Using `verged`

`verged` is the full node daemon. The image starts it by default, so no binary name is needed after the image name.

Useful container commands:

```sh
# Show daemon logs
docker logs -f vergedaemon

# Stop the daemon cleanly
docker stop --time 120 vergedaemon

# Start an existing stopped container again
docker start vergedaemon

# Remove a stopped container without deleting $HOME/.VERGE
docker rm vergedaemon
```

To run the daemon in the foreground for troubleshooting, omit `-d` and `--restart`:

```sh
docker run --rm -it \
  --name vergedaemon \
  -p 21102:21102 \
  -v "$HOME/.VERGE:/coin/home" \
  vergecurrency/verge:27.2
```

Extra arguments placed after the image name replace the default command. Include the standard daemon arguments when doing this:

```sh
docker run --rm -it \
  -v "$HOME/.VERGE:/coin/home" \
  vergecurrency/verge:27.2 \
  verged -daemon=0 -datadir=/coin/home -printtoconsole -debug=net
```

## Using `verge-cli`

`verge-cli` sends RPC requests; the daemon must already be running for these commands. Use `docker exec` to run the client inside that container:

```sh
docker exec vergedaemon verge-cli -datadir=/coin/home getnetworkinfo
docker exec vergedaemon verge-cli -datadir=/coin/home getblockchaininfo
docker exec vergedaemon verge-cli -datadir=/coin/home getwalletinfo
docker exec vergedaemon verge-cli -datadir=/coin/home getnewaddress
docker exec vergedaemon verge-cli -datadir=/coin/home help
docker exec vergedaemon verge-cli -datadir=/coin/home help sendtoaddress
```

For shorter interactive use, open a shell in the container:

```sh
docker exec -it vergedaemon bash
verge-cli -datadir=/coin/home getblockchaininfo
verge-cli -datadir=/coin/home help
exit
```

Keep `-datadir=/coin/home` in client commands. Without it, the client defaults to `$HOME/.VERGE` inside the container, which is `/coin/home/.VERGE`, and will not find the daemon's configuration or cookie.

You can also add a host-shell helper. For Bash or Zsh:

```sh
verge-cli() {
  docker exec vergedaemon verge-cli -datadir=/coin/home "$@"
}

verge-cli getblockchaininfo
```

For PowerShell:

```powershell
function verge-cli {
    docker exec vergedaemon verge-cli -datadir=/coin/home @args
}

verge-cli getblockchaininfo
```

## Using `verge-tx`

`verge-tx` creates and inspects raw transactions. It does not need the daemon to be running for operations that only use arguments supplied on the command line:

```sh
docker run --rm vergecurrency/verge:27.2 verge-tx -help
docker run --rm vergecurrency/verge:27.2 verge-tx -create
docker run --rm vergecurrency/verge:27.2 verge-tx -json '<raw-transaction-hex>'
docker run --rm vergecurrency/verge:27.2 verge-tx -txid '<raw-transaction-hex>'
```

Options such as `-json` and `-txid` precede the transaction hex. For transactions intended for broadcast across the PoS transition, use the synchronized daemon's transaction RPCs so the active network's replay-protected format and signing rules are applied. Unconfirmed legacy transactions may need to be recreated and re-signed after activation; see the upstream RPC reference.

## PQ payments and network status

Inspect capabilities and activation state without changing the wallet:

```sh
docker exec vergedaemon verge-cli -datadir=/coin/home getpqinfo
docker exec vergedaemon verge-cli -datadir=/coin/home getposinfo
docker exec vergedaemon verge-cli -datadir=/coin/home getposnetworkstats
```

`getpqinfo.signing.backend_available` should be `true`. Check `chain.pq_spending_active` separately: an available cryptographic backend does not mean the activation height has been reached. `getpqinfo` works with or without a wallet and does not require `txindex` or a reindex.

Once PQ rules are active, create a receiving address and immediately save a full wallet backup:

```sh
docker exec vergedaemon verge-cli -datadir=/coin/home getnewpqaddress receiving
docker exec vergedaemon verge-cli -datadir=/coin/home \
  backupwallet /coin/home/wallet-pq-backup.dat
```

Use a fresh backup filename for each backup you intend to retain, and keep a copy outside the node's data directory. Encrypted wallets must be unlocked to generate PQ keys. Receiving to a new PQ address does not convert coins still held at legacy addresses; moving them requires an on-chain transaction and fees.

## StealthPQ receiving codes

StealthPQ lets a sender pay a reusable receiving code while creating a fresh PQ destination for each payment. Mainnet codes start with `vergespqmain`; copy the complete code exactly, preserving case. This is not complete anonymity: amounts, destinations, announcements, registration inputs, and later spends remain public.

With `verged` already running, inspect the registration and sending commands and your wallet's scan status:

```sh
docker exec vergedaemon verge-cli -datadir=/coin/home help getnewstealthpqcode
docker exec vergedaemon verge-cli -datadir=/coin/home help getstealthpqcode
docker exec vergedaemon verge-cli -datadir=/coin/home liststealthpqcodes
docker exec vergedaemon verge-cli -datadir=/coin/home help sendtostealthpqaddress
docker exec vergedaemon verge-cli -datadir=/coin/home getwalletinfo
```

Follow the RPC help to register a code; registration is an on-chain operation requiring active PQ rules, funds, and fees. Wait until the code is ready, then create a new complete wallet backup before sharing it. Keep the backup outside the node's data directory. Repeat the backup after every registration; a recovery phrase or older backup does not include the new scan material.

After each daemon startup, unlock an encrypted wallet once so StealthPQ scanning can catch up. You can then relock it and continue receiving for that session; spending requires an unlock. Check `getwalletinfo.stealthpq_scan_status` separately from blockchain synchronization and payment confirmations.

Senders need the recipient's registration block available on disk, which matters for pruned nodes. Consult the tagged upstream RPC reference before sending; a receiving code is distinct from an ordinary `vergeqx1...` payment address.

## Headless staking

Staking is disabled per wallet until enabled. Inspect the wallet and bond state first:

```sh
docker exec vergedaemon verge-cli -datadir=/coin/home getstakinginfo
docker exec vergedaemon verge-cli -datadir=/coin/home listbonds
docker exec vergedaemon verge-cli -datadir=/coin/home help setstaking
docker exec vergedaemon verge-cli -datadir=/coin/home help createbond
docker exec vergedaemon verge-cli -datadir=/coin/home help unbond
```

Opting in can automatically lock mature funds into on-chain bonds. For example, the following enables staking while keeping 10,000 XVG liquid:

```sh
docker exec vergedaemon verge-cli -datadir=/coin/home setstaking true 10000
```

Use your intended reserve amount, keep complete current wallet backups, and wait for the node to synchronize. An encrypted wallet must be unlocked for signing. Bonds need maturity and snapshot eligibility before participating. `createbond` explicitly broadcasts a bond even if automatic staking is disabled.

To disable automatic staking:

```sh
docker exec vergedaemon verge-cli -datadir=/coin/home setstaking false
```

Disabling staking or stopping the container does not unbond funds. Unbonding is a separate transaction with a 20,160-block delay. Do not run the same active staking credentials in multiple containers. `getblockchaininfo` reports PoW rollback protection before the transition and PoS finality protection afterward.

## PQ secure messaging

Messaging is disabled by default in `verged`. To opt in, add `smsg=1` to the mounted `VERGE.conf` and restart the container:

```sh
docker restart --time 120 vergedaemon
docker exec vergedaemon verge-cli -datadir=/coin/home smsgnewaddress docker-chat
docker exec vergedaemon verge-cli -datadir=/coin/home \
  backupwallet /coin/home/wallet-messaging-backup.dat
```

The response includes a local messaging `address`, a complete `QXchat1...` chatkey, and a fingerprint. Back up the new keys before sharing the chatkey and verify fingerprints with contacts. A chatkey is distinct from a `vergeqx1...` coin address.

With an unlocked wallet and spendable funds for the message payment and transaction fee:

```sh
docker exec vergedaemon verge-cli -datadir=/coin/home \
  smsgsend YOUR_LOCAL_MESSAGING_ADDRESS RECIPIENT_QXchat1_CHATKEY "Hello from Verge" true 31
docker exec vergedaemon verge-cli -datadir=/coin/home smsginbox all
docker exec vergedaemon verge-cli -datadir=/coin/home smsgoutbox all
```

Replace both uppercase placeholders with actual values. Compatible peers must support PQ messaging. Encrypted message content stays off-chain; the funding transaction is public. PQ messaging between upgraded participants is independent of the PoS activation height.

## Testnet

Use a separate persistent directory and include `-testnet` in both daemon and CLI commands. Testnet has no mainnet funds:

```sh
mkdir -p "$HOME/.VERGE-testnet"
docker run -d \
  --name vergetestnet \
  --restart unless-stopped \
  --health-cmd='verge-cli -datadir=/coin/home -testnet getblockchaininfo' \
  -p 21104:21104 \
  -v "$HOME/.VERGE-testnet:/coin/home" \
  vergecurrency/verge:27.2 \
  verged -daemon=0 -datadir=/coin/home -testnet -printtoconsole

docker exec vergetestnet verge-cli -datadir=/coin/home -testnet getpqinfo
docker exec vergetestnet verge-cli -datadir=/coin/home -testnet getposinfo
```

Testnet PQ rules begin at height 1 and PoS at height 5,000. The health-check override ensures it queries testnet RPC instead of the default mainnet RPC port.

## Configuration and persistent data

The host directory `$HOME/.VERGE` is mounted at `/coin/home` in the container. It contains `VERGE.conf`, wallets, blocks, and other node data. Removing or replacing the container does not remove this host directory.

The container runs as UID/GID `1000` by default, so a bind-mounted data directory must be writable by that user. Custom IDs can be selected while building the image:

```sh
docker build \
  --build-arg VERGE_UID="$(id -u)" \
  --build-arg VERGE_GID="$(id -g)" \
  -t vergecurrency/verge:27.2 .
```

The default command enables console logging, uses `/coin/home` as the data directory, and forces foreground mode with `-daemon=0`, overriding `daemon=1` in `VERGE.conf`. Keep `daemon=0` (or omit it) in Docker-specific configs. If you replace the image's default command, include `-daemon=0` yourself; the container needs a foreground process on every network.

## Ports and data

- `21102`: P2P port
- `20102`: RPC port
- `/coin/home`: persistent Verge data and configuration

The Quick start publishes P2P only. RPC remains private inside the container for `docker exec` clients. External RPC clients need explicit `rpcbind`, `rpcallowip`, and authentication configuration; publishing port 20102 alone does not configure RPC access. See the upstream [RPC authentication guide](https://github.com/vergecurrency/verge/blob/v27.2/share/rpcauth/README.md).

## Local validation and image publishing

After building locally, run the same isolated regression-network check used by CI:

```sh
docker run --rm -i --network none --entrypoint sh \
  vergecurrency/verge:27.2 -es < tests/headless-smoke.sh

# Verify that the default mainnet command overrides daemon=1 in the config.
sh tests/foreground-smoke.sh vergecurrency/verge:27.2
```

The RPC/PQ test uses regtest to check daemon/CLI RPC access, ML-DSA-44 address creation, ML-KEM-768 messaging-key creation, wallet backup, and clean shutdown. The foreground regression starts the image's actual default command against a fresh mainnet data volume containing `daemon=1`, checks that it stays running and answers RPC, then verifies clean shutdown. Both tests use disposable wallets, disable networking, and remove their containers and anonymous data volumes. They do not send funds or validate live-network synchronization.

The GitHub workflow builds and tests pull requests. Successful builds on `master` publish `vergecurrency/verge:27.2` and `vergecurrency/verge:latest` to Docker Hub. Use the versioned tag to select this release explicitly.

Each workflow run resolves the Core release tag to its current source commit and passes that commit into the Docker build. If the upstream tag is updated without changing its version number, the changed commit invalidates the source checkout cache. The build verifies the checkout and records the commit in the image label `org.vergecurrency.core.revision`.

To publish an updated release under the same version number, run **Build and test Docker image** from the Actions tab using **Run workflow** on `master` (or push a commit to `master`). After all tests pass, it replaces both the versioned tag and `latest`; no new GitHub release is needed. Users must pull the image again and recreate their container to receive the replacement. Pin an image digest if you need an immutable build.

## Support

[Join the Verge Discord server](https://discord.gg/vergecurrency).
