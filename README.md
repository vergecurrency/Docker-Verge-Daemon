![docker](https://raw.githubusercontent.com/vergecurrency/Docker-Verge-Daemon/master/docker.png)

[![Build and test Docker image](https://github.com/vergecurrency/Docker-Verge-Daemon/actions/workflows/dockerfile-build-test.yml/badge.svg)](https://github.com/vergecurrency/Docker-Verge-Daemon/actions/workflows/dockerfile-build-test.yml)

# Docker Verge Daemon

This image builds the headless Verge Core v26.10.2 applications on Ubuntu 24.04:

- `verged`
- `verge-cli`
- `verge-tx`

The image uses a multi-stage build, so compilers, source code, and build dependencies are not included in the runtime image.

## Build

```sh
git clone https://github.com/vergecurrency/Docker-Verge-Daemon.git
cd Docker-Verge-Daemon
docker build -t vergecurrency/verge:26.10.2 .
```

To build another Verge release:

```sh
docker build --build-arg VERGE_VERSION=v26.10.2 -t vergecurrency/verge:26.10.2 .
```

## Quick start

The Verge programs run inside Docker; they do not need to be installed on the host. Create a persistent data directory first:

```sh
mkdir -p "$HOME/.VERGE"
```

Create `$HOME/.VERGE/VERGE.conf`:

```ini
rpcuser=username123
rpcpassword=rpcpassword123
txindex=1
```

Start `verged` in the background:

```sh
docker run -d \
  --name vergedaemon \
  --restart unless-stopped \
  -p 21102:21102 \
  -p 20102:20102 \
  -v "$HOME/.VERGE:/coin/home" \
  vergecurrency/verge:26.10.2
```

Follow startup and synchronization progress:

```sh
docker logs -f vergedaemon
```

Press `Ctrl+C` to stop following the log; the daemon continues running. Confirm that it is responding:

```sh
docker exec vergedaemon verge-cli -datadir=/coin/home getblockchaininfo
```

## Using `verged`

`verged` is the full node daemon. The image starts it by default, so no binary name is needed after the image name.

Useful container commands:

```sh
# Show daemon logs
docker logs -f vergedaemon

# Stop the daemon cleanly
docker exec vergedaemon verge-cli -datadir=/coin/home stop

# Start an existing stopped container again
docker start vergedaemon

# Remove the container without deleting $HOME/.VERGE
docker rm -f vergedaemon
```

To run the daemon in the foreground for troubleshooting, omit `-d` and `--restart`:

```sh
docker run --rm -it \
  --name vergedaemon \
  -p 21102:21102 \
  -p 20102:20102 \
  -v "$HOME/.VERGE:/coin/home" \
  vergecurrency/verge:26.10.2
```

Extra arguments placed after the image name replace the default command. Include the standard daemon arguments when doing this:

```sh
docker run --rm -it \
  -v "$HOME/.VERGE:/coin/home" \
  vergecurrency/verge:26.10.2 \
  verged -datadir=/coin/home -printtoconsole -debug=net
```

## Using `verge-cli`

Use `docker exec` to run `verge-cli` inside the running daemon container:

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
verge-cli getblockchaininfo
verge-cli help
exit
```

The container's `HOME` is already `/coin/home`, so `-datadir=/coin/home` is optional when commands are run through `docker exec`.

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
docker run --rm vergecurrency/verge:26.10.2 verge-tx -help
docker run --rm vergecurrency/verge:26.10.2 verge-tx -create
docker run --rm vergecurrency/verge:26.10.2 verge-tx -json '<raw-transaction-hex>'
docker run --rm vergecurrency/verge:26.10.2 verge-tx -txid '<raw-transaction-hex>'
```

## Configuration and persistent data

The host directory `$HOME/.VERGE` is mounted at `/coin/home` in the container. It contains `VERGE.conf`, wallets, blocks, and other node data. Removing or replacing the container does not remove this host directory.

The container runs as UID/GID `1000` by default, so a bind-mounted data directory must be writable by that user. Custom IDs can be selected while building the image:

```sh
docker build \
  --build-arg VERGE_UID="$(id -u)" \
  --build-arg VERGE_GID="$(id -g)" \
  -t vergecurrency/verge:26.10.2 .
```

The default command already enables console logging and uses `/coin/home` as the data directory. Do not set `daemon=1` in `VERGE.conf`; the container itself provides process supervision.

## Ports and data

- `21102`: P2P port
- `20102`: RPC port
- `/coin/home`: persistent Verge data and configuration

## Support

[Join the Verge Discord server](https://discord.gg/vergecurrency).
