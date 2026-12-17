# macOS VM runner hardening

How a strict Tart macOS guest keeps several runner users apart from each other and from the admin user. This is the
isolation model behind `strict_runners_per_vm` on macOS.

```mermaid
---
config:
  layout: dagre
---
flowchart TB
  guest["Tart macOS guest\n(strict_runners_per_vm > 1)"]

  subgraph perUser["One Unix user per runner"]
    r1["kinhin-r1\nUID/GID 601"]
    r2["kinhin-r2\nUID/GID 602"]
    admin["admin user\npassword replaced\n(passwordless sudo)"]
  end

  guest -- each runner runs as its own user --> perUser

  subgraph beforeStart["Before any runner starts"]
    lock["lockGuestAdminScript\ndscl passwd + authonly\nScreen Sharing off"]
    agent["stopGuestAgentScript\nTart guest agent disabled\nand stopped"]
  end

  subgraph whenFinished["When a runner finishes"]
    reap["reapRunnerUserScript\nkill loop, launchctl bootout, ipcrm\nunlock and sweep files, delete user/group/home"]
  end

  subgraph networkLayer["Loopback network"]
    pf["pf rdr on lo0\nIPv4 + IPv6"]
    proxy["proxy addresses\n127.0.0.254\nfd6b:696e:6869:6e00::1\nport 45999"]
    netgate["root launchd daemon\nkinhin-netgate\npcblist_n + DIOCNATLOOK\nlistener/sender owner check"]
  end

  guest -- before runners --> lock
  lock --> agent
  agent -- admin password locked, agent off --> perUser
  guest -- finished runner --> reap
  reap -- removes its user only --> perUser

  r1 -- lo0 TCP/UDP --> pf
  r2 -- lo0 TCP/UDP --> pf
  pf -- no rdr: proxy to/from proxy --> proxy
  pf -- everything else on lo0 --> netgate
  netgate -- drops cross-runner sockets --> r1
  netgate -- allows same-user / root / admin --> r1
```

## What each layer does

### Runner user boundary

Each runner runs as its own Unix user (`kinhin-r1`, `kinhin-r2`, …). `createRunnerUserScript` makes the user
idempotently with UID and GID `600 + N` (601, 602, … on macOS) and a home directory of mode 0700. Each user has its
own primary group and a home directory only it can read; its agent and work directories are mode 0750 and no other
runner user is in their group. Under `strict` the created users are kept out of the `docker` group. The SSH/admin
user keeps read access (on macOS through an ACL entry), so kinhin can still stream logs. See
[Runner users in shared VMs](../runner-images.md#runner-users-in-shared-vms).

### Admin password lock

`lockGuestAdminScript` runs before any runner starts, as the SSH user with `sudo`. It replaces the guest admin
user's password with a random value that nothing keeps and verifies the result:

- On macOS it calls `dscl . -passwd` with the stock image default (`admin`) as the old password first, because a
  SecureToken user refuses a root reset without it; a user without a token takes the plain root reset. It then checks
  `dscl . -authonly` accepts the new password and refuses the default. It also disables and boots out Screen Sharing
  (`com.apple.screensharing`), which otherwise listens on port 5900 on every address in the stock image.
- On Linux it sets the password with `chpasswd` and fails unless the shadow hash changed. The account is not locked,
  so `sshd` can still log in with a key.
- If the lock cannot be verified, the script exits non-zero and the instance is refused.

### Guest agent

Tart's guest agent runs inside the guest and does what the host asks (`tart exec`). It runs commands as the `admin`
user, who has passwordless `sudo`, and asks for no password. macOS lets any user of the guest connect to the guest's own
vsock address, so a runner user could reach the agent and go round the password lock. pf does not see vsock, and the
agent cannot tell who is calling.

`stopGuestAgentScript` runs right after the password lock, before any runner user exists, in every isolation mode. It
disables the agent's `launchd` job, boots it out and kills what is left. If the agent still runs or still listens, the
script fails and the VM is deleted. From then on kinhin works in the guest over SSH only.

Running `tart exec` by hand does not work in these VMs while the fleet runs them.

A VM with one runner keeps the agent: its jobs already run as `admin`. Linux guests keep it too, because they
[refuse the connection](linux-tart-runner-hardening.md#guest-agent).

### Reaping a finished runner

A runner takes one job, ever. When the forge no longer lists it, `reapRunnerUserScript` removes everything of its user
while siblings keep running:

- It boots out the user's `launchd` domain first, so a `KeepAlive` job cannot respawn, then kills every process as
  the user (`kill -9 -1`) in a loop for up to 30 seconds, with `pkill -9 -U` and `pkill -9 -u` for stragglers; if any
  process is still alive it fails.
- It clears the user's crontab and its System V shared memory, semaphores and queues (`ipcs`/`ipcrm`).
- It unlocks (`chflags nouchg,nouappnd`) and deletes every file it owns in the shared
  directories and the system directories a live attack found writable (`/private/tmp`, `/private/var/tmp`,
  `/private/var/folders`, `/Users/Shared`, `/Library`, `/private/var/at`, `/private/var/db`,
  `/private/var/protected`, `/private/var/OOPJit`, `/System/Library/AssetsV2`, `/opt`, `/usr/local`).
- It deletes the user and group and removes the home directory, then checks again that the user, its processes, its
  IPC and its files are gone. A user that is already gone is success.

The fleet watcher confirms a runner is finished on a fresh forge read before removing its user, and after repeated
failures deletes the whole VM rather than leave a finished job's user beside a running one.

### Loopback network

pf redirects every TCP and UDP connection on `lo0` (IPv4 and IPv6) except traffic to or from the proxy's two loopback
addresses:

- `127.0.0.254`
- `fd6b:696e:6869:6e00::1`
- port `45999`

The proxy aliases are added to `lo0` before the daemon starts. The root gatekeeper daemon (`kinhin-netgate`, installed
at `/usr/local/libexec/kinhin-netgate.pl` and started by the `dev.kinhin.netgate` LaunchDaemon) listens on those proxy
addresses. For each connection it asks pf for the original destination (`DIOCNATLOOK`), reads the sender and listener
owners from the kernel socket tables (`net.inet.{tcp,udp}.pcblist_n`), and drops the connection when a runner user
tries to reach a socket another runner user owns. Same-user loopback, root and other non-runner users (the admin
user, system daemons) are allowed.

After loading the rules, the script probes the behaviour from inside the guest: a listener per runner user and
connections as each user to its own listener (must work) and to a sibling's (must fail), on `127.0.0.1`, `::1` and
the guest's `en0` address when it has one. If pf refuses the rules, the gatekeeper does not start or become ready, or
the probe fails, the script refuses to share the guest (fail closed).

## What was verified live

`strict_runners_per_vm` was attacked on a real macOS 26.6.2 VM (the local `xcode` image): the admin password lock,
sibling files, processes, keychain, signals, `su`/`sudo` and cleanup of a finished runner held. The pf `rdr` gatekeeper
was installed and probed, then attacked live (`RunnerUsersNetworkHostileLiveTests`): sibling TCP and UDP connections
failed on IPv4, IPv6 and the VM address, including proxy-alias source spoofing, destination-alias and UDP source
spoofing, while own-user loopback and admin controls worked. These suites ran as part of the full
`scripts/hostile.sh`, which passed end to end with nothing skipped on
December 16 and runs again on the final code before the tag.

Later live tests added attacks:

- **Found and fixed before release:** a runner user connected to Tart's guest agent over the VM's own vsock address and
  the agent answered. Running a command through it was not attempted. Clean-up also left System V IPC, and files inside
  locked folders in shared places.
- **Held:** debugger access (`task_for_pid`) to a sibling's process, and reading or removing a sibling's shared memory.
- **After clean-up:** the guest's data volume was searched for files with the finished user's id, and none were left.

## What is still open

- A runner user can see a sibling's command-line arguments with `ps`.
- A runner user can restart a sibling's or the admin user's `launchctl` jobs with `launchctl kickstart`.
- Port squatting and connection-table exhaustion (denial of service) and traffic to remote hosts remain shared; the
  gatekeeper separates local sockets only.
- Shared temporary directories, disk, memory and the kernel are shared between runner users.

This is per-guest isolation between runner users and the admin user. It is not a guarantee against a job that already
runs as root. For untrusted code, keep `strict_runners_per_vm: 1` (the default; `strict` ignores `runners_per_vm`).
See [Isolation](../isolation.md#what-is-verified) and
[Security](../security.md#known-limits).
