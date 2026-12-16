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
  forge[\"CI provider\ndispatches a job\"]

  subgraph control[\"kinhin control plane\"]
    engine[\"FleetEngine\"]
    route[\"route job to runtime pool\"]
    boot[\"boot a runner instance\"]
    bootstrap[\"bootstrap runner\nagent + work dir\"]
  end

  subgraph runtime[\"runtime pool\"]
    tartMac[\"Tart macOS\"]
    tartLin[\"Tart Linux\"]
    docker[\"Docker\"]
    host[\"host mode\"]
  end

  subgraph guest[\"strict guest (strict_runners_per_vm > 1)\"]

    subgraph ids[\"runner identity\"]
      r1[\"kinhin-r1\nUID 1000+\"]
      r2[\"kinhin-r2\nUID 1000+\"]
      adminUser[\"admin user\n(passwordless sudo)\"]
    end

    subgraph limits[\"limits\"]
      pri[\"ulimit -S -u 512\"]
      hri[\"ulimit -H -u 512\"]
    end

    subgraph macIsolation[\"macOS isolation layers\"]
      ps[\"/usr/local/bin/ps\n(non-setuid)\"]
      lc[\"(deny mach-bootstrap)\nblock launchctl\"]
    end

    subgraph linuxIsolation[\"Linux isolation layers\"]
      procCmd[\"/proc/*/cmdline\nper-owner\"]
      net[\"iptables/nftables\nloopback policy\"]
    end

    subgraph network[\"loopback network (macOS)\"]
      pf[\"pf rdr on lo0\"]
      netgate[\"kinhin-netgate\"]
      proxyAddr[\"127.0.0.254\n:45999\"]
    end

    subgraph sandbox[\"job sandbox\"]
      shell[\"job shell\nunder sandbox-exec\"]
    end

  end

  forge -- job --> engine
  engine -- route --> route
  route -- runtime --> boot
  boot -- start instance --> bootstrap
  bootstrap -- runs job as --> ids

  ids --> limits
  macIsolation -- applies to --> shell
  linuxIsolation -- applies to --> shell
  network -- isolates --> shell

  r1 -- ps --> ps
  shell -- blocked from siblings/admin --> lc
```

This view ties together:

- the fleet control plane (demand → runtime pool → instance → runner user)
- the per-runner identity and limits
- the isolation layers that differ by OS
- the loopback network that sits on top on macOS
