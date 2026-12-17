---
outline: [2, 3]
---

# Routing and isolation depth

How a job on a strict Tart macOS or Linux guest is isolated from sibling runners and the admin user, from demand to job shell.

```mermaid
---
config:
  layout: dagre
---
flowchart TB
  forge["CI provider"]

  subgraph control["kinhin control plane"]
    engine["FleetEngine"]
    route["route demand to a runtime pool"]
    boot["boot a runner instance"]
    bootstrap["bootstrap the runner\nagent and work directory"]
  end

  subgraph guest["Tart guest with several runners (runners_per_vm > 1)"]
    lock["admin password replaced\nmacOS: Tart guest agent stopped\nbefore any runner starts"]

    subgraph ids["one Unix user per runner"]
      r1["kinhin-r1\nmacOS: UID 601"]
      r2["kinhin-r2\nmacOS: UID 602"]
    end

    subgraph macNet["macOS guest: loopback gatekeeper"]
      pf["pf rdr on lo0"]
      netgate["kinhin-netgate\nproxy port 45999"]
    end

    subgraph linuxNet["Linux guest: shared network\n(never under strict)"]
      open["no per-user rule\nkinhin prints a warning"]
    end
  end

  forge -- queue demand --> engine
  engine --> route
  route --> boot
  boot --> bootstrap
  bootstrap -- starts each agent as its own user --> ids
  forge -- dispatches jobs --> ids
  lock -- runs first --> ids
  ids -- "macOS: lo0 TCP and UDP" --> pf
  pf --> netgate
  ids -- "Linux: loopback" --> open
```

This view ties together:

- the fleet control plane (demand → runtime pool → instance → runner user)
- the separate Unix user each runner gets, and what runs before any runner starts: the admin password lock and, on macOS, stopping Tart's guest agent
- the network difference: a macOS guest checks loopback traffic between runner users, a Linux guest does not
