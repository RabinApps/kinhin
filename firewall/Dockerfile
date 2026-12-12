# The guest firewall of `isolation: strict` containers (main.go). kinhin builds it on first use:
#   --target initfs  the init image Apple `container` boots each strict container with (`--init-image`)
#   --target helper  the short-lived helper that loads the same rules into a Docker container's network namespace
# The Go toolchain is pinned by digest and the modules by go.sum.
#
# For initfs, kinhin adds vminit.tar.gz to the build context: the root filesystem layer of the init image the installed
# `container` release uses (the host and vminitd must speak the same protocol). It cannot be a FROM: its image config
# names the compressed layer's digest as the diffID, which BuildKit refuses.
ARG GOLANG=docker.io/library/golang:1.27-alpine@sha256:116c17d8c68fa18fe4d06e6701246279c4640780f2b45d91282fa33b3bc8e3b1

FROM ${GOLANG} AS build
WORKDIR /src
COPY go.mod go.sum ./
RUN go mod download && go mod verify
COPY main.go ./
RUN CGO_ENABLED=0 go build -mod=readonly -trimpath -buildvcs=false -ldflags="-s -w -buildid=" -o /kinhin-firewall .

FROM scratch AS helper
COPY --from=build /kinhin-firewall /kinhin-firewall
ENTRYPOINT ["/kinhin-firewall"]

FROM build AS unpack
ADD vminit.tar.gz /vminit/
RUN mv /vminit/sbin/vminitd /vminit/sbin/vminitd.real && cp /kinhin-firewall /vminit/sbin/vminitd

FROM scratch AS initfs
COPY --from=unpack /vminit/ /
