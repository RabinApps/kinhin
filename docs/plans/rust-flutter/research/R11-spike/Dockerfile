FROM gitea/runner:3.5.0 AS runner
FROM ubuntu:24.04
RUN apt-get update -qq \
 && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
      ca-certificates curl git jq libatomic1 rsync sudo unzip xz-utils zsh \
 && rm -rf /var/lib/apt/lists/*
COPY --from=runner /usr/local/bin/gitea-runner /opt/gitea-runner/gitea-runner
