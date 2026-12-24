# R11 spike

Scripts behind [R11](../R11-swift-baseline.md). Any `kinhin` binary that speaks the same CLI and RPC can be timed with them, so the Rust one is measured
the same way. Linux only (`/proc`, Docker). Run one suite at a time on an idle machine.

```bash
# From the repository root. 172.17.0.1 is Docker's bridge address: this host and the containers both reach it.
spike=docs/plans/rust-flutter/research/R11-spike
work=$(mktemp -d)
"$spike/gitea.sh" 172.17.0.1 "$work/token"
docker build -t baseline-runner "$spike"

swift build -c release --product kinhin --static-swift-stdlib
strip --strip-debug -o "$work/kinhin" .build/release/kinhin
export KINHIN_BIN="$work/kinhin" GITEA_URL=http://172.17.0.1:3000 GITEA_TOKEN_FILE="$work/token" \
    GITEA_REPO=bench/demo GITEA_CONTAINER=baseline-gitea RUNNER_IMAGE=baseline-runner

"$spike/run.py" cli      # 40 runs of each command (10 of auth and doctor)
"$spike/run.py" http     # the server's own time for the requests the Gitea client makes
"$spike/run.py" daemon   # start, RPC, one idle minute
"$spike/run.py" jobs     # real jobs: 6 single ones, then 12 at once (about 3 minutes)

# The Swift Gitea client, in process.
swift build -c release --package-path "$spike/client" --scratch-path "$work/client-build" --static-swift-stdlib
"$work/client-build/release/client" "$GITEA_URL" "$GITEA_REPO" "$GITEA_TOKEN_FILE" 200

# Containers, with a config.yaml that sets `runtimes: default: docker` and `docker: image: baseline-runner`.
"$KINHIN_BIN" bench boot casual large --runtime docker --thorough --json

docker rm -f -v baseline-gitea && docker rmi baseline-runner && rm -r "$work"
```

- `Dockerfile` stands in for `kinhin image prepare --docker`, which downloads from gitea.com. It takes `gitea-runner` 3.5.0, kinhin's pinned fallback, from
  the official image on Docker Hub, and leaves out the toolchain helper and the patched runner build that `strict` uses on old servers.
- `results/` holds the raw output of the first run on the machine described in R11.
