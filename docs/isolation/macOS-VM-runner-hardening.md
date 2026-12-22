# macOS VM runner hardening

How a strict Tart macOS guest keeps several runner users apart from each other and from the admin user. This is the
isolation model behind `runners_per_vm` above 1 under `isolation: strict`.

```mermaid
flowchart TB
  %% kinhin: view=iso title="Two runners in one strict macOS VM: separate users, with a gatekeeper on loopback traffic"
  subgraph guest["Strict Tart macOS guest, runners_per_vm > 1"]
    admin["admin user<br>password replaced,<br>keeps sudo"]
    agent["Tart guest agent<br>stopped before any<br>runner user exists"]
    r1["kinhin-r1<br>UID 601"]
    r2["kinhin-r2<br>UID 602"]
    netgate["kinhin-netgate<br>checks loopback<br>TCP and UDP"]
    shared["Shared in this VM<br>kernel, CPU,<br>disk, /tmp"]
  end
  admin -- "stops" --> agent
  admin -- "starts as its own user" --> r1
  admin -- "starts as its own user" --> r2
  r1 -- "pf rdr on lo0" --> netgate
  r2 -- "pf rdr on lo0" --> netgate
  %% kinhin: guest role=macos side=top-right pside=left
  %% kinhin: admin role=host col=0 row=1.5 side=top-left pcol=0.2 prow=1.7 pside=top-left
  %% kinhin: agent role=host shape=tile open=true col=0 row=0 side=top-left pcol=0.2 prow=3.1 pside=bottom-left
  %% kinhin: r1 role=macos shape=room col=1.9 row=0 side=bottom-right pcol=0 prow=0 pside=top-right
  %% kinhin: r2 role=macos shape=room col=1.9 row=3 side=bottom-right pcol=1.9 prow=1.9 pside=bottom
  %% kinhin: netgate role=kinhin shape=gate col=1.9 row=1.5 side=bottom-right pcol=1.7 prow=0.2 pside=bottom-right
  %% kinhin: shared role=neutral shape=tile open=true under=r1,r2 side=bottom-left pside=top-left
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

A VM with two runners was attacked on macOS 26.6.2 (the local `xcode` image): the admin password lock,
sibling files, processes, keychain, signals, `su`/`sudo` and cleanup of a finished runner held. The pf `rdr` gatekeeper
was installed and probed, then attacked live (`RunnerUsersNetworkHostileLiveTests`): sibling TCP and UDP connections
failed on IPv4, IPv6 and the VM address, including proxy-alias source spoofing, destination-alias and UDP source
spoofing, while own-user loopback and admin controls worked. These suites ran as part of the full
`scripts/hostile.sh`, which passed end to end with nothing skipped on
December 21 (it first did on December 16).

Attacks added after December 16 ran in it too:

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
runs as root. For untrusted code, keep `runners_per_vm: 1` (the default).
See [Isolation](../isolation.md#what-is-verified) and
[Security](../security.md#known-limits).
