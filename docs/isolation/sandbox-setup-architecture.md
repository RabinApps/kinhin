# Sandbox setup architecture

How `sandbox setup` prepares the macOS sandbox a job runs in: the container, the system service, the rules, and the root gatekeeper daemon.

```mermaid
---
config:
  layout: dagre
---
flowchart TB
  admin[\"admin user on the Mac\"]

  subgraph setup[\"sudo kinhin sandbox setup\"]
    node[\"Node, ripgrep, srt\"]
    sandboxExec[\"sandbox-exec\"]
    service[\"systemd / launchd service\"]
    rules[\"sandbox rules\"]
    netgate[\"kinhin-netgate\nroot gatekeeper daemon\"]
  end

  subgraph guest[\"strict Tart macOS guest\"]

    subgraph runnerSandbox[\"one job sandbox\"]
      job[\"job shell\"]
      safePs[\"/usr/local/bin/ps\n(non-setuid)\"]
      profile[\"(deny mach-bootstrap)\nprofile\"]
    end

    ulimit[\"ulimit -S -u 512\nulimit -H -u 512\"]

    subgraph network[\"loopback network\"]
      pf[\"pf rdr on lo0\"]
      proxy[\"proxy on 127.0.0.254 / fd6b:696e:6869:6e00::1 :45999\"]
      rdr[\"all other lo0 → netgate\"]
    end

    r1[\"kinhin-r1 runner\"]
    r2[\"kinhin-r2 runner\"]
    adminUser[\"admin user\"]
  end

  admin -- provisions --> setup
  setup -- required by job sandboxes --> guest
  job -- runs under --> sandboxExec
  sandboxExec -- profile --> profile
  profile -- blocks --> launchctl[\"launchctl kickstart / bootstrap / detach\"]

  job -- ps --> safePs
  safePs -- visible: own args only --> r1

  r1 -- lo0 --> pf
  r2 -- lo0 --> pf
  pf -- to proxy --> proxy
  pf -- other --> rdr
  rdr -- to --> netgate
  netgate -- drop cross-runner sockets --> r1
  netgate -- allow same-user / root / admin --> r1

  r1 -- process cap --> ulimit
  r2 -- process cap --> ulimit
```

## What `sandbox setup` installs

`sandbox setup` is the one-time macOS setup a strict fleet needs. It installs the binaries and service a job sandbox depends on:

- `node`, `ripgrep`, and the pinned `srt` (the sandbox runtime runner uses)
- `sandbox-exec` (found by `locate("sandbox-exec")` in `SandboxRequirements`)

Then it starts the system service that keeps the loopback network isolation running in each strict guest.

## The job sandbox

A job shell runs under `sandbox-exec` with the `(deny mach-bootstrap)` profile. That profile blocks:

- `launchctl kickstart -k`
- `launchctl bootstrap`
- `launchctl detach`

That is what closes the two `launchctl` hostile tests:

- `LEAK:kickstart-sibling-job`
- `LEAK:kickstart-admin-job`

The safe non-setuid `/usr/local/bin/ps` is used instead of the setuid `/bin/ps`, and it is invoked under sandbox-exec. That closes the ps hostile test:

- `LEAK:sibling-argv-in-ps`

## Per-runner limits

Each runner user gets:

```sh
ulimit -S -u 512
ulimit -H -u 512
```

That is the same POSIX recipe used on Linux Tart guests. It caps each runner user's process count.

## Loopback network

pf redirects every TCP and UDP connection on `lo0` (IPv4 and IPv6) except traffic to or from the proxy's two loopback addresses:

- `127.0.0.254`
- `fd6b:696e:6869:6e00::1`
- port `45999`

Everything else on `lo0` goes to the root gatekeeper daemon (`kinhin-netgate`). The daemon reads the kernel socket table and drops connections where a runner user tries to reach a socket owned by another runner user. Same-user loopback, root and other non-runner users are allowed.

## One thing this does not do

The sandbox does not make a root job safe. A job already running as root is still root. For untrusted code, use `runners_per_vm: 1`.
