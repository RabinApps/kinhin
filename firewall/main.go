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
