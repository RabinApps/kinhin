# macOS VM runner hardening

How a strict Tart macOS guest keeps several runner users apart from each other and from the admin user. This is the isolation model behind `strict_runners_per_vm` on macOS.

```mermaid
---
config:
  layout: dagre
---
flowchart TB
  guest[\"Tart macOS guest\n(strict_runners_per_vm > 1)\"]

  subgraph perUser[\"One Unix user per runner\"]
    r1[\"kinhin-r1\nUID 1000+\"]
    r2[\"kinhin-r2\nUID 1000+\"]
    admin[\"admin user\n(passwordless sudo)\"]
  end

  guest -- each runner runs as its own user --> perUser

  subgraph limits[\"Per-runner limits\"]
    tout[\"ulimit -S -u 512\"]
    thout[\"ulimit -H -u 512\"]
  end

  subgraph psLayer[\"Process listing\"]
    realPs[\"/bin/ps\n(setuid root)\"]
    safePs[\"/usr/local/bin/ps\n(non-setuid, under sandbox)\"]
  end

  subgraph launchctlLayer[\"Launchd access\"]
    lc[\"launchctl bootstrap / detach\necho 'deny mach-bootstrap'\nblocks these\"]
  end

  subgraph networkLayer[\"Loopback network\"]
    pf[\"pf rdr on lo0\n→ proxy\"]
    netgate[\"root gatekeeper daemon\nkinhin-netgate\npeer-owner checks\"]
    proxyAddr[\"127.0.0.254\nfd6b:696e:6869:6e00::1\n:45999\"]
  end

  r1 --> tout
  r2 --> tout
  tout --> thout
  r1 -- lists processes --> psLayer
  r2 -- lists processes --> psLayer
  realPs -- visible: all process args --> r1
  safePs -- visible: own args only --> r1

  lc -- blocked --> r1
  lc -- blocked --> r2

  r1 -- lo0 traffic --> pf
  r2 -- lo0 traffic --> pf
  pf -- to proxy addresses --> proxyAddr
  pf -- all other lo0 --> netgate
  netgate -- drops cross-runner sockets --> r1
  netgate -- allows same-runner / root / admin --> r1
```

## What each layer does

### Runner user boundary

Each runner runs as its own Unix user (`kinhin-r1`, `kinhin-r2`, …). Each user has its own:

- primary group
- home directory that only it can read
- agent and work directories (mode 0750), with no other runner user in its group

The SSH/admin user keeps read access (on macOS through an ACL entry), so kinhin can still stream logs. See [Runner users in shared VMs](runner-images.md#runner-users-in-shared-vms).

### Process limit

Each runner hard-caps the number of processes it can start:

```sh
ulimit -S -u 512
ulimit -H -u 512
```

This is POSIX, so the same ulimit recipe is reused on Linux Tart guests too.

### Process listing

The stock `/bin/ps` is setuid root and shows sibling command lines. With strict runner isolation, jobs use a safe non-setuid `/usr/local/bin/ps` instead. That copy is invoked under sandbox-exec, so it cannot be used to leak sibling argv.

The hostile test for this is `LEAK:sibling-argv-in-ps` in `RunnerUsersHostileLiveTests`.

### launchd access

The `(deny mach-bootstrap)` sandbox profile blocks `launchctl kickstart -k` and `launchctl bootstrap/detach` so a runner user cannot restart sibling or admin jobs. The hostile tests for this are:

- `LEAK:kickstart-sibling-job`
- `LEAK:kickstart-admin-job`

### Loopback network

pf redirects every TCP/UDP connection on `lo0` (IPv4 and IPv6) except traffic to or from the proxy's two loopback addresses:

- `127.0.0.254`
- `fd6b:696e:6869:6e00::1`
- port `45999`

Everything else on `lo0` goes to the root gatekeeper daemon (`kinhin-netgate`). The daemon reads the kernel socket table through `net.inet.{tcp,udp}.pcblist_n`, asks pf for the original destination with `DIOCNATLOOK`, and drops connections where a runner user tries to reach a socket owned by another runner user. Same-user loopback, root and other non-runner users (the admin user, system daemons) are allowed.

## What this does not do

This is per-guest isolation between runner users and the admin user. It is not a guarantee against a job that already runs as root, and a Linux guest with shared Docker access is root-equivalent inside the guest. For untrusted code, use `runners_per_vm: 1`.
