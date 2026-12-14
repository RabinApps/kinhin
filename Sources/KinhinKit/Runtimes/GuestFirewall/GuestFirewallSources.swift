// Generated from firewall/ by scripts/firewall-embed.py. Do not edit by hand:
// GuestFirewallTests fails when this file and the sources differ.

enum GuestFirewallSources {
    /// File text by its name under firewall/.
    static let files: [String: String] = [
        "Dockerfile": dockerfile,
        "go.mod": goMod,
        "go.sum": goSum,
        "main.go": mainGo,
    ]

    private static let dockerfile = #"""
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
        """#

    private static let goMod = #"""
        module github.com/rabinapps/kinhin/firewall

        go 1.27

        require (
        	github.com/google/nftables v0.3.0
        	golang.org/x/sys v0.28.0
        )

        require (
        	github.com/google/go-cmp v0.6.0 // indirect
        	github.com/mdlayher/netlink v1.7.3-0.20250113171957-fbb4dce95f42 // indirect
        	github.com/mdlayher/socket v0.5.0 // indirect
        	golang.org/x/net v0.33.0 // indirect
        	golang.org/x/sync v0.6.0 // indirect
        )
        """#

    private static let goSum = #"""
        github.com/google/go-cmp v0.6.0 h1:ofyhxvXcZhMsU5ulbFiLKl/XBFqE1GSq7atu8tAmTRI=
        github.com/google/go-cmp v0.6.0/go.mod h1:17dUlkBOakJ0+DkrSSNjCkIjxS6bF9zb3elmeNGIjoY=
        github.com/google/nftables v0.3.0 h1:bkyZ0cbpVeMHXOrtlFc8ISmfVqq5gPJukoYieyVmITg=
        github.com/google/nftables v0.3.0/go.mod h1:BCp9FsrbF1Fn/Yu6CLUc9GGZFw/+hsxfluNXXmxBfRM=
        github.com/mdlayher/netlink v1.7.3-0.20250113171957-fbb4dce95f42 h1:A1Cq6Ysb0GM0tpKMbdCXCIfBclan4oHk1Jb+Hrejirg=
        github.com/mdlayher/netlink v1.7.3-0.20250113171957-fbb4dce95f42/go.mod h1:BB4YCPDOzfy7FniQ/lxuYQ3dgmM2cZumHbK8RpTjN2o=
        github.com/mdlayher/socket v0.5.0 h1:ilICZmJcQz70vrWVes1MFera4jGiWNocSkykwwoy3XI=
        github.com/mdlayher/socket v0.5.0/go.mod h1:WkcBFfvyG8QENs5+hfQPl1X6Jpd2yeLIYgrGFmJiJxI=
        github.com/vishvananda/netns v0.0.4 h1:Oeaw1EM2JMxD51g9uhtC0D7erkIjgmj8+JZc26m1YX8=
        github.com/vishvananda/netns v0.0.4/go.mod h1:SpkAiCQRtJ6TvvxPnOSyH3BMl6unz3xZlaprSwhNNJM=
        golang.org/x/net v0.33.0 h1:74SYHlV8BIgHIFC/LrYkOGIwL19eTYXQ5wc6TBuO36I=
        golang.org/x/net v0.33.0/go.mod h1:HXLR5J+9DxmrqMwG9qjGCxZ+zKXxBru04zlTvWlWuN4=
        golang.org/x/sync v0.6.0 h1:5BMeUDZ7vkXGfEr1x9B4bRcTH4lpkTkpdh0T/J+qjbQ=
        golang.org/x/sync v0.6.0/go.mod h1:Czt+wKu1gCyEFDUtn0jG5QVvpJ6rzVqr5aXyt9drQfk=
        golang.org/x/sys v0.28.0 h1:Fksou7UEQUWlKvIdsqzJmUmCX3cZuD2+P3XyyzwMhlA=
        golang.org/x/sys v0.28.0/go.mod h1:/VUhepiaJMQUp4+oa/7Zr1D23ma6VTLIYjOOTFZPUcA=
        """#

    private static let mainGo = #"""
        // Command kinhin-firewall loads the nftables rules of an `isolation: strict` Linux container: it reaches the public
        // internet and nothing else. Outbound IPv6 and every private, link-local, multicast and host address are rejected, and
        // new inbound connections are dropped.
        //
        // It runs in one of two ways:
        //   - as /sbin/vminitd of an Apple container init image (PID 1 of the VM): it loads the rules before any interface is
        //     up, then execs the real vminitd. It execs vminitd even when the rules do not load: kinhin probes every strict
        //     container before anything runs in it and removes one the rules do not hold in. Stopping the VM instead hangs
        //     `container` 1.7.1, and with it every other container start on the Mac.
        //   - as `kinhin-firewall apply [CIDR…]` in a short-lived helper container that joins a Docker container's network
        //     namespace.
        //
        // Extra IPv4 blocks (the host's own public addresses) come from the arguments, or from the kernel argument
        // kinhin_block=CIDR,CIDR for the init image.
        package main

        import (
        	"fmt"
        	"net/netip"
        	"os"
        	"path/filepath"
        	"strings"
        	"syscall"

        	"github.com/google/nftables"
        	"github.com/google/nftables/binaryutil"
        	"github.com/google/nftables/expr"
        	"golang.org/x/sys/unix"
        )

        const (
        	tableName   = "kinhin"
        	realVminitd = "/sbin/vminitd.real"
        	blockEnv    = "kinhin_block"
        )

        // blocked is every IPv4 range that is not the public internet.
        var blocked = []string{
        	"0.0.0.0/8",        // this network (Linux connects it to itself)
        	"10.0.0.0/8",       // private
        	"100.64.0.0/10",    // carrier-grade NAT, Tailscale
        	"127.0.0.0/8",      // loopback (allowed on lo only)
        	"168.63.129.16/32", // Azure's host services, on a public address
        	"169.254.0.0/16",   // link-local, cloud metadata
        	"172.16.0.0/12",    // private
        	"192.0.0.0/24",     // protocol assignments
        	"192.0.2.0/24",     // documentation
        	"192.88.99.0/24",   // 6to4 relay
        	"192.168.0.0/16",   // private, and Apple container's networks
        	"198.18.0.0/15",    // benchmarking
        	"198.51.100.0/24",  // documentation
        	"203.0.113.0/24",   // documentation
        	"224.0.0.0/4",      // multicast
        	"240.0.0.0/4",      // reserved, broadcast
        }

        func prefixes(extra []string) ([]netip.Prefix, error) {
        	var result []netip.Prefix
        	for _, text := range append(append([]string{}, blocked...), extra...) {
        		if !strings.Contains(text, "/") {
        			text += "/32"
        		}
        		prefix, err := netip.ParsePrefix(text)
        		if err != nil || !prefix.Addr().Is4() {
        			return nil, fmt.Errorf("not an IPv4 address or range: %q", text)
        		}
        		result = append(result, prefix.Masked())
        	}
        	return result, nil
        }

        func interfaceName(name string) []byte {
        	data := make([]byte, unix.IFNAMSIZ)
        	copy(data, name)
        	return data
        }

        func onLoopback(key expr.MetaKey) []expr.Any {
        	return []expr.Any{
        		&expr.Meta{Key: key, Register: 1},
        		&expr.Cmp{Op: expr.CmpOpEq, Register: 1, Data: interfaceName("lo")},
        		&expr.Verdict{Kind: expr.VerdictAccept},
        	}
        }

        func family(protocol byte) []expr.Any {
        	return []expr.Any{
        		&expr.Meta{Key: expr.MetaKeyNFPROTO, Register: 1},
        		&expr.Cmp{Op: expr.CmpOpEq, Register: 1, Data: []byte{protocol}},
        	}
        }

        // reject answers at once (ICMP "administratively prohibited"), so a job's connect fails instead of hanging.
        func reject() expr.Any {
        	return &expr.Reject{Type: unix.NFT_REJECT_ICMPX_UNREACH, Code: unix.NFT_REJECT_ICMPX_ADMIN_PROHIBITED}
        }

        func load(extra []string) error {
        	ranges, err := prefixes(extra)
        	if err != nil {
        		return err
        	}
        	conn, err := nftables.New()
        	if err != nil {
        		return err
        	}
        	// Add, delete, add: replaces a table left by an earlier run, in one transaction.
        	table := &nftables.Table{Family: nftables.TableFamilyINet, Name: tableName}
        	conn.AddTable(table)
        	conn.DelTable(table)
        	table = conn.AddTable(table)

        	accept, drop := nftables.ChainPolicyAccept, nftables.ChainPolicyDrop
        	chain := func(name string, hook *nftables.ChainHook, policy *nftables.ChainPolicy) *nftables.Chain {
        		return conn.AddChain(&nftables.Chain{
        			Name: name, Table: table, Type: nftables.ChainTypeFilter, Hooknum: hook,
        			Priority: nftables.ChainPriorityFilter, Policy: policy,
        		})
        	}
        	output := chain("output", nftables.ChainHookOutput, &accept)
        	input := chain("input", nftables.ChainHookInput, &drop)
        	chain("forward", nftables.ChainHookForward, &drop)
        	rule := func(target *nftables.Chain, exprs ...expr.Any) {
        		conn.AddRule(&nftables.Rule{Table: table, Chain: target, Exprs: exprs})
        	}

        	rule(output, onLoopback(expr.MetaKeyOIFNAME)...)
        	rule(output, append(family(unix.NFPROTO_IPV6), reject())...)
        	// IPv4 options: a source route would name a public first hop and a private destination.
        	rule(output, append(family(unix.NFPROTO_IPV4),
        		&expr.Payload{DestRegister: 1, Base: expr.PayloadBaseNetworkHeader, Offset: 0, Len: 1},
        		&expr.Cmp{Op: expr.CmpOpNeq, Register: 1, Data: []byte{0x45}},
        		reject())...)
        	for _, prefix := range ranges {
        		address := prefix.Addr().As4()
        		mask := binaryutil.BigEndian.PutUint32(^uint32(0) << (32 - prefix.Bits()))
        		if prefix.Bits() == 0 {
        			mask = []byte{0, 0, 0, 0}
        		}
        		rule(output, append(family(unix.NFPROTO_IPV4),
        			&expr.Payload{DestRegister: 1, Base: expr.PayloadBaseNetworkHeader, Offset: 16, Len: 4},
        			&expr.Bitwise{SourceRegister: 1, DestRegister: 1, Len: 4, Mask: mask, Xor: []byte{0, 0, 0, 0}},
        			&expr.Cmp{Op: expr.CmpOpEq, Register: 1, Data: address[:]},
        			reject())...)
        	}

        	rule(input, onLoopback(expr.MetaKeyIIFNAME)...)
        	rule(input,
        		&expr.Ct{Key: expr.CtKeySTATE, Register: 1},
        		&expr.Bitwise{
        			SourceRegister: 1, DestRegister: 1, Len: 4,
        			Mask: binaryutil.NativeEndian.PutUint32(expr.CtStateBitESTABLISHED | expr.CtStateBitRELATED),
        			Xor:  binaryutil.NativeEndian.PutUint32(0),
        		},
        		&expr.Cmp{Op: expr.CmpOpNeq, Register: 1, Data: binaryutil.NativeEndian.PutUint32(0)},
        		&expr.Verdict{Kind: expr.VerdictAccept})

        	if err := conn.Flush(); err != nil {
        		return fmt.Errorf("loading the rules: %w", err)
        	}
        	fmt.Printf("kinhin-firewall: loaded, %d ranges blocked\n", len(ranges))
        	return nil
        }

        func split(list string) []string {
        	return strings.FieldsFunc(list, func(r rune) bool { return r == ',' })
        }

        // boot is PID 1 of an Apple container VM. It must always reach vminitd (see the package comment).
        func boot() {
        	loadOrReport(split(os.Getenv(blockEnv)))
        	err := syscall.Exec(realVminitd, os.Args, os.Environ())
        	fmt.Fprintf(os.Stderr, "kinhin-firewall: cannot start %s: %v\n", realVminitd, err)
        }

        // loadOrReport loads the rules; a failure, a panic included, is only printed (`container logs --boot`). The rules are
        // one transaction, so a failure leaves none, which the host's probe sees.
        func loadOrReport(extra []string) {
        	defer func() {
        		if reason := recover(); reason != nil {
        			fmt.Fprintf(os.Stderr, "kinhin-firewall: %v: no rules loaded\n", reason)
        		}
        	}()
        	if err := load(extra); err != nil {
        		fmt.Fprintf(os.Stderr, "kinhin-firewall: %v: no rules loaded\n", err)
        	}
        }

        func main() {
        	if os.Getpid() == 1 && filepath.Base(os.Args[0]) == "vminitd" {
        		boot()
        		os.Exit(1)
        	}
        	if len(os.Args) < 2 || os.Args[1] != "apply" {
        		fmt.Fprintln(os.Stderr, "usage: kinhin-firewall apply [CIDR…]")
        		os.Exit(2)
        	}
        	if err := load(os.Args[2:]); err != nil {
        		fmt.Fprintf(os.Stderr, "kinhin-firewall: %v\n", err)
        		os.Exit(1)
        	}
        }
        """#

}
