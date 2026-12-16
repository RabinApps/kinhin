# Linux Tart VM runner hardening

How a strict Tart Linux guest keeps several runner users apart from each other. This is the isolation model behind `strict_runners_per_vm` on Linux.

```mermaid
---
config:
  layout: dagre
---
flowchart TB
  guest[\"Tart Linux guest\n(strict_runners_per_vm > 1)\"]

  subgraph perUser[\"One Unix user per runner\"]
    r1[\"kinhin-r1\nUID 1000+"]
    r2[\"kinhin-r2\nUID 1000+"]
    admin[\"admin user\n(passwordless sudo)"]
  end

  guest -- each runner runs as its own user --> perUser

  subgraph limits[\"Per-runner limits\"]
    tout[\"ulimit -S -u 512"]
    thout[\"ulimit -H -u 512"]
  end

  subgraph nsLayer[\"namespaces (where used)\"]
    pidns[\"PID namespace\nprocess table per runner"]
    netns[\"network namespace\n(used by container-based jobs)"]
  end

  subgraph procLayer[\"process listing\"]
    procCmdline[\"/proc/self/cmdline\nper-process"]
    tcpCmdline[\"/proc/<pid>/cmdline\nvisible per owner"]
  end

  subgraph networkLayer[\"network hardening\"]
    iptables[\"iptables/nftables\non the loopback"]
    bridge[\"custom bridge / loopback policy"]
  end

  r1 --> tout
  r2 --> tout
  tout --> thout

  r1 -- starts processes --> nsLayer
  r2 -- starts processes --> nsLayer
  nsLayer <--> procLayer

  r1 -- loopback traffic --> iptables
  r2 -- loopback traffic --> iptables
```

## What each layer does

### Runner user boundary

Like macOS, each runner runs as its own Unix user. A job on one runner user cannot read another runner user's home directory, agent files, or work tree.

The same runner-user boundary exists on Linux guests and on Docker-container jobs where runner users are used.

### Process limit

Each runner uses the same ulimit recipe as macOS:

```sh
ulimit -S -u 512
ulimit -H -u 512
```

This caps the number of processes a runner user can start.

### Process listing

On Linux, `/proc/<pid>/cmdline` is per-process: a runner user can read the cmdline of processes it owns, but not of another runner user. The live hostile test for this is `OPEN:sibling-argv-in-proc-cmdline` in `RunnerUsersLinuxHostileLiveTests`.

Unlike macOS, there is no setuid `ps`, so the `launchctl` class of attack does not exist on Linux.

### Network hardening

The remaining piece on Linux is loopback network isolation. The current model uses iptables/nftables plus a custom bridge/loopback policy. This is the gap noted in [security.md](../security.md) and [Isolation](../isolation.md): a pf rdr-equivalent (iptables/nftables) and a gatekeeper daemon for Linux loopback traffic.

## What this does not do yet

- Linux loopback hardening behind a gatekeeper daemon is the remaining gap, not the process/user boundary.
- A Linux guest with shared Docker access is root-equivalent inside the guest. If a job can use the Docker socket, it can start a privileged container, become root, and read every sibling runner's credentials.

For untrusted code, use `runners_per_vm: 1`.
