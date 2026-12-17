# How kinhin isolates jobs

This page explains, in plain English, how kinhin keeps one job or task from
reaching another, and from reaching your Mac. It is an overview. For exact
settings and limits, see [Isolation](../isolation.md) and [Security](../security.md).

## What "isolation" means here

kinhin runs each CI job in its own place: a virtual machine (VM) or a container.
The job cannot see the files, processes or memory of another job, or of your Mac,
unless kinhin lets it. Tasks (scripts you run locally) can run in a sandbox
instead. The strength depends on the `isolation:` setting and the runtime.

## The three tiers

- **Tier A: a VM or microVM.** A Tart VM (macOS or Linux) or an Apple
  `container` microVM. Each has its own kernel. This is the strongest option
  and the default for CI jobs.
- **Tier B: a sandbox.** A macOS Seatbelt sandbox around one task, with private
  home, temp and working directories. The kernel and your user account are
  shared. Used for tasks, not CI jobs.
- **Tier C: none.** The job runs as the user that runs kinhin. No isolation.
  Use only for code you fully trust.

## VMs: Tart (macOS and Linux)

Tart runs macOS or Linux guests on Apple's Virtualization framework. Each guest
has its own kernel. kinhin prepares a base image, then boots a fresh copy for
a job and deletes it afterwards.

What this protects against:

- Reading or writing another instance's files, processes and `/tmp`.
- Changing the base image, so the next job starts clean.
- Reading your home folder, Keychain and `~/.ssh`: the guest has none of them.

What it does not protect against:

- The LAN and this Mac, unless `strict` is on. See "Strict mode" below.
- Registration material in the guest. A job can read the token its own runner
  registered with. See the known limits in [Security](../security.md).
- A hypervisor or kernel-level escape. The boundary is only as strong as the
  Virtualization framework.

Apple allows only two macOS VMs at a time on a Mac.

## Containers: Apple `container` and Docker

Apple `container` runs each container in its own lightweight VM. Docker runs
containers on a shared Linux kernel. kinhin can use either.

- Under `strict`, an Apple container gets its own network and a firewall. See
  "Strict containers" below.
- Under `shared` or `none`, containers reach your LAN and this Mac.
- Docker runners share one Linux kernel even under `strict`. Prefer Tart VMs
  for stronger isolation.

## Strict mode (`isolation: strict`)

`isolation:` is `strict` by default. It means:

- One runner per VM (or `strict_runners_per_vm` for a weaker, multi-runner
  VM; see below).
- One job per instance.
- Tart VMs must use Softnet. They reach only DNS and DHCP on this Mac.
- No shared toolchain cache.
- Linux containers drop capabilities and set `no-new-privileges`.

### Softnet and the macOS netgate

Under `strict`, Tart VMs boot behind Softnet. Softnet is a small proxy that
sits between the VM and the network. On a macOS guest with several strict
runner users, kinhin installs a root gatekeeper daemon (`kinhin-netgate`)
under pf `rdr` rules on `lo0`. The gatekeeper listens on two proxy addresses
(`127.0.0.254` and `fd6b:696e:6869:6e00::1`, port `45999`) and checks the
kernel socket tables to find who owns the sender and the listener. It drops a
runner user's TCP or UDP connection to a socket owned by another runner user,
over loopback or the VM's own address. Own-user loopback, root and the admin
user still work.

kinhin probes this in the guest after installing it: each runner's own
loopback service must work and a sibling's must fail. If the gatekeeper does
not start, pf refuses the rules, or the probe fails, the guest is refused
(fail closed). The proxy aliases are added before the gatekeeper starts.

The macOS gatekeeper was attacked live on macOS 26.6.2 (see
[What is verified](../isolation.md#what-is-verified) and
[macOS VM runner hardening](macOS-VM-runner-hardening.md)). Linux guests keep
a fully shared network stack: nftables cannot see a listener's owner, so no
per-user rule is installed. See
[Linux Tart VM runner hardening](linux-tart-runner-hardening.md).

### Strict containers

A `strict` Linux container reaches public IPv4 addresses and nothing else.
nftables rules in its network namespace refuse private, link-local, multicast
and reserved ranges, IPv6, IPv4 options, and connections from outside. The
container uses public DNS (`1.1.1.1`, `1.0.0.1`), not your router. A job has
no `NET_ADMIN` or `NET_RAW`, so it cannot change the rules. kinhin tests the
rules before the job starts and removes the container if they fail.

Limits: public addresses learned later are not blocked; a public address that
leads back into your network (port forwarding) is not covered; and a container
with `runner_sandbox` has `SYS_ADMIN`, which could undo the rules if the job
broke out. Strict containers were attacked live for this release.

### Strict runners per VM

`strict_runners_per_vm` (default 1, up to 8) runs several runners in one VM,
each as its own Unix user (`kinhin-r1`, `kinhin-r2`, ...). There is no VM
boundary between them, only a Unix user boundary. kinhin replaces the guest
admin password with a random one before any runner starts, so a runner user
cannot `su` to admin. On macOS it also switches Screen Sharing off, and turns
off Tart's guest agent, which would run commands as admin for any user of the
guest ([details](macOS-VM-runner-hardening.md#guest-agent)). A finished
runner's user is removed while its siblings keep working; if it cannot be
removed cleanly, the VM is deleted.

What a job can still do to a sibling in such a VM: read process arguments (on
Linux through `/proc`, and on macOS through `ps`), plant files in shared temp
directories, and starve it of CPU or memory. On macOS a runner user can also
restart a sibling's or the admin user's `launchctl` jobs, and port squatting,
connection-table exhaustion and traffic to remote hosts remain shared. On
Linux the whole network stack is shared. The kernel is shared. Use this only
for your own repositories and trusted contributors.

## Shared mode (`isolation: shared`)

`shared` keeps the old behaviour: several runners per VM, a private copy of the
shared cache per instance, and `runner_user_sudo` applies. Runner users are
still separate Unix users, but sudo can be granted. The admin password is
replaced, and on macOS the guest agent is turned off, as above. This is weaker than
`strict` and is meant for your own CI where you want speed or a warm cache.

On Linux, `runner_sandbox: true` can put several shared-mode runners in their
own PID, mount and IPC namespaces with a private temp space and
`no_new_privs`. The kernel and network are still shared; see
[Security](../security.md#sandboxed-runners).

## None mode (`isolation: none`)

No isolation. The job runs as your user. Use only for code you fully trust.

## Sandbox users on the host (tasks)

Tasks can run in a sandbox. Under `isolation: shared`, the sandbox runs as your
user. Under `isolation: strict` with `runtime: sandboxed`, it runs as a
separate hidden macOS user (`_kinhinsb1`, `_kinhinsb2`, ...). You install
these users once with `sudo "$(command -v kinhin)" sandbox setup` (or
`sandbox install`), and remove them with `sudo "$(command -v kinhin)" sandbox
uninstall`. Setup also copies Node, ripgrep and `srt` where the users can read
them. Each run has a private directory and a private temp space. What a run leaves in
the user's home and temp folders is deleted, locked files included, and the
user is not used again if anything remains. The kernel,
shared temp folders and what any user of this Mac can read are still shared.
See [Sandbox setup architecture](sandbox-setup-architecture.md).

## What kinhin does to protect jobs and credentials

- Guest SSH is key-only. `image prepare` turns off password login.
- Tokens stay out of reach. They live in the Keychain, not in config files.
  Registration scripts travel over stdin, so tokens do not appear in `ps`.
  The log redactor masks token formats.
- Forge instances use HTTPS. Plain HTTP is refused unless you allow it.
- Config values cannot inject shell. Toolchain entries are allow-listed.
- The daemon socket and local files are private (owner-only).
- Host mode is repo-scoped. A host route needs every account scoped to one
  repository.
- Updates are verified. Sparkle installs only signed archives.

## Can the host get into a VM to steal credentials?

Yes. The host (you, or anyone with access to your Mac) can reach a VM. The VM
runs on your Mac, and kinhin uses SSH keys and Tart's guest agent to control
it. (In a macOS VM with several runners the agent is turned off, and kinhin
uses SSH alone.) The host operator can inspect the guest, read its files and processes, and
see registration material that a job can also see. kinhin's isolation is
between jobs and between jobs and the network; it is not a boundary against the
host operator. Treat your Mac as trusted. If you do not trust the operator of
the Mac, do not run untrusted jobs on it.

Uncertainty: the exact access paths (SSH keys, guest agent) are based on the
docs and source; kinhin does not document a separate "host cannot access VM"
guarantee. The host is assumed trusted.

## What is not verified

Every tier was attacked live for this release (`scripts/hostile.sh`, end to
end on one Mac; it runs again on the final code before the tag), but only with the attacks listed in "What is verified" in
[Isolation](../isolation.md#what-is-verified). Host routes, real forges or
agents, other devices on the LAN, and kernel or hypervisor escapes were not
attacked.

## See also

- [Isolation](../isolation.md) — full settings and limits, and what is verified.
- [Security](../security.md) — threat model and known limits.
- [macOS VM runner hardening](macOS-VM-runner-hardening.md)
- [Linux Tart VM runner hardening](linux-tart-runner-hardening.md)
- [Sandbox setup architecture](sandbox-setup-architecture.md)
- [Runtimes](../runtimes.md) — Softnet setup.
