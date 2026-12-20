---
outline: [2, 3]
---

# Routing and isolation depth

How a job on a strict Tart macOS or Linux guest is isolated from sibling runners and the admin user, from demand to job shell.

```mermaid
flowchart TB
  %% kinhin: view=flat title="From queued job to a runner user inside a Tart guest with several runners"
  forge["CI provider"]
  subgraph control["kinhin on your Mac"]
    engine["FleetEngine<br>routes demand to a runtime pool"]
    boot["Boot a guest<br>from the base image"]
  end
  subgraph guest["Tart guest, runners_per_vm > 1"]
    lock["Lock down the guest<br>admin password replaced, macOS guest agent stopped"]
    users["Create one Unix user per runner"]
    r1["kinhin-r1<br>macOS: UID 601"]
    r2["kinhin-r2<br>macOS: UID 602"]
    mac["macOS, strict: netgate<br>checks loopback TCP and UDP between runners"]
    linux["Linux, never strict: shared network<br>no check between runners"]
  end
  forge -- "queued jobs and runner state" --> engine
  engine --> boot
  boot -- "over SSH, as admin" --> lock
  lock --> users
  users --> r1
  users --> r2
  forge -- "dispatches jobs" --> guest
  r1 --> mac
  r2 --> mac
  r1 -.-> linux
  r2 -.-> linux
  %% kinhin: forge role=forge icon=cloud
  %% kinhin: control role=kinhin
  %% kinhin: engine role=kinhin icon=gear
  %% kinhin: boot role=kinhin icon=play
  %% kinhin: lock role=kinhin icon=lock
  %% kinhin: users role=kinhin icon=user
  %% kinhin: r1 role=host icon=user
  %% kinhin: r2 role=host icon=user
  %% kinhin: mac role=macos icon=shield
  %% kinhin: linux role=linux icon=cloud open=true
```

This view ties together:

- the fleet control plane (demand → runtime pool → instance → runner user)
- the separate Unix user each runner gets, and what runs before any runner starts: the admin password lock and, on macOS, stopping Tart's guest agent
- the network difference: under `strict`, a macOS guest checks loopback traffic between runner users, a Linux guest does not
