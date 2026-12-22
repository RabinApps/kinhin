# Linux Tart VM runner hardening

How a Tart Linux guest with several runners keeps their users apart from each other. `strict` never shares a Linux VM: the
runner users share the whole network stack, so it keeps one runner in each, whatever `runners_per_vm` says. This page
applies to `runners_per_vm` above 1 under `isolation: shared` or `none`.

```mermaid
flowchart TB
  %% kinhin: view=iso title="Two runners in one Linux VM: separate users on one shared network"
  subgraph guest["Tart Linux guest (shared or none), runners_per_vm > 1"]
    admin["admin user<br>password replaced,<br>keeps sudo"]
    r1["kinhin-r1<br>no sudo by default,<br>may use Docker"]
    r2["kinhin-r2<br>no sudo by default,<br>may use Docker"]
    net["Shared network<br>no check between<br>runners"]
    shared["Shared in this VM<br>kernel, CPU,<br>disk, /tmp"]
  end
  admin -- "starts as its own user" --> r1
  admin -- "starts as its own user" --> r2
  r1 <-- "loopback open" --> net
  r2 <-- "loopback open" --> net
  %% kinhin: guest role=linux side=top-right pside=left
  %% kinhin: admin role=host col=0 row=1.8 side=top pcol=0.18 prow=1.5 pside=bottom-left
  %% kinhin: r1 role=linux shape=room col=1.8 row=0 side=bottom-right pcol=0 prow=0 pside=top-right
  %% kinhin: r2 role=linux shape=room col=1.8 row=3.6 side=bottom-right pcol=1.68 prow=1.68 pside=bottom
  %% kinhin: net role=neutral shape=tile open=true col=1.8 row=1.8 side=bottom-right pcol=1.5 prow=0.18 pside=bottom-right
  %% kinhin: shared role=neutral shape=tile open=true under=r1,r2 side=bottom-left pside=top-left
```

## What each layer does

### Runner user boundary

Each runner runs as its own Unix user (`kinhin-r1`, `kinhin-r2`, …) created idempotently with `useradd -m -U`. Each has
its own primary group, a home directory only it can read (mode 0700), and agent and work directories (mode 0750) with no
other runner user in their group. They get no `sudo` unless you set `runner_user_sudo: true`. If the guest has Docker,
they join the `docker` group (and the group that owns `/var/run/docker.sock`), and a job can use Docker to become root
inside the guest; use `runners_per_vm: 1` there. The SSH/admin user keeps read access through the directory group, so
kinhin can still stream logs.
See [Runner users in shared VMs](../runner-images.md#runner-users-in-shared-vms).

### Admin password lock

`lockGuestAdminScript` runs before any runner starts (`chpasswd` with a random password, then fails unless the shadow
hash changed). The account is not locked, because `sshd` with PAM can refuse a locked account even for a key; kinhin
reaches the guest with its key and the guest agent, so neither needs the password. If the lock cannot be verified, the
instance is refused.

### Guest agent

Tart's guest agent runs commands as the `admin` user for the host (`tart exec`). A runner user's connection to it over
the VM's own vsock address was refused in a live attack, so Linux guests keep the agent. macOS guests allow the
connection, so kinhin [turns the agent off there](macOS-VM-runner-hardening.md#guest-agent).

### Reaping a finished runner

A runner takes one job, ever. When the forge no longer lists it, `reapRunnerUserScript` removes everything of its user
while siblings keep running:

- It kills every process as the user (`kill -9 -1`) in a loop for up to 30 seconds, with `pkill -9 -U` and `pkill -9
  -u` for stragglers. Linux zombies (whose parent does not reap them) are not counted as alive; if a real process is
  still alive the script fails.
- It removes the user's crontab, its System V shared memory, semaphores and queues (`ipcs`/`ipcrm`), and every file
  it owns in `/tmp`, `/var/tmp`, `/dev/shm`, `/var/mail`, `/var/spool`, `/opt`, `/var/crash`, `/run/lock`,
  `/run/screen` and `/dev/mqueue`.
- It deletes the account and group (`userdel -r -f`, `groupdel`) and checks again that the user, its processes, its
  IPC and its files are gone. A user that is already gone is success.

The fleet watcher confirms a runner is finished on a fresh forge read before removing its user, and after repeated
failures deletes the whole VM rather than leave a finished job's user beside a running one.

### Network stack (shared)

Linux guests keep a fully shared network stack. nftables and iptables owner matches cannot recognise the owner of a
listening socket (the socket is not known for the first SYN, and loopback orphans the packet), so `kinhin` installs no
per-user rule. A runner user can reach a sibling's loopback and VM-address listeners. A per-user network boundary needs
a network namespace per runner, which changes how runners are launched.

## What was verified live

An Ubuntu VM with two runners was attacked (`ghcr.io/cirruslabs/ubuntu:latest`,
`RunnerUsersLinuxHostileLiveTests`): the admin password lock, a sibling's files, processes, signals, `su`/`sudo`,
privileged groups, System V shared memory and clean-up of a finished runner held. The suite ran as part of the full
`scripts/hostile.sh`, which passed end to end with nothing skipped on
December 21 (it first did on December 16).

Attacks by a runner user added after December 16 ran in it too, and held: connecting to Tart's guest agent over vsock,
`ptrace` and `/proc/PID/mem` on a sibling, and `systemctl`, `systemd-run`, `loginctl` and `pkexec`. After clean-up, the
whole guest was searched for files with the finished user's id, and none were left.

## What is still open

- A sibling's command line is readable in `/proc/<pid>/cmdline` (`OPEN:sibling-argv-in-proc-cmdline`).
- System V IPC can be listed and planted (`OPEN:sibling-ipc-listing`, `OPEN:ipc-plant`).
- `/tmp`, `/var/tmp` and `/dev/shm` are shared (`OPEN:shared-tmp-plant`, `OPEN:shared-var-tmp-plant`,
  `OPEN:shared-dev-shm-plant`).
- The loopback network is shared (`OPEN:sibling-loopback-port`).
- Shared disk, memory and the kernel are shared; a job can starve another of CPU or memory.

For untrusted code, keep `isolation: strict` (the default).
See [Isolation](../isolation.md#what-is-verified) and
[Security](../security.md#known-limits).
