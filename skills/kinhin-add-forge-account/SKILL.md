---
name: kinhin-add-forge-account
description: Connect an existing kinhin install to a CI forge account - GitHub, Gitea, Forgejo, GitLab CE, Azure DevOps, Buildkite or Bitbucket - or, opt-in, to Kinhin Relay. Use when the user wants kinhin to serve jobs from another repo, org, project, forge or Relay.
---

# Add a forge account

One fleet can serve several forges at once. Run `kinhin help` for the current flags.

**Beta status:** GitHub, Gitea, Forgejo, GitLab CE, Azure DevOps Services, Buildkite and Bitbucket Cloud are supported. Azure DevOps needs
an offline placeholder agent in its pool to scale from zero
(<https://kinhin.dev/guide/forges/azuredevops#empty-pools>); Azure DevOps Server is untested. Buildkite
has run only on apple/container under `isolation: strict`: tell the user that other runtimes and `isolation: shared` are untested.
Bitbucket needs `min_runners: 1` with `max_runners: 2` or more, and `isolation: shared` for Docker and the host (see the `kinhin-configure` skill). It has run on Docker and apple/container with `shared`, and on Tart macOS and Linux VMs and apple/container under `strict`.

## Steps

1. Pick a name (lowercase letters, digits, `-`, `_`) and the scope (see the `kinhin-configure` skill for the scope shape
   per forge).
2. Add the account:

```bash
kinhin auth add NAME --<github|gitlab|gitea|forgejo|azuredevops|buildkite|bitbucket> --scope SCOPE [--instance URL]
```

   `--instance` is required for Gitea, Forgejo, GitLab CE and Azure DevOps (`https://dev.azure.com/ORG`), and optional for GitHub (GHES or GHEC hosts). Buildkite and Bitbucket take none; their scopes are `org-slug/cluster` and `workspace/repo`. The command
   prints the token permissions that forge needs.
3. Store the token: `kinhin auth set --account NAME`. Do not paste tokens into chat, and avoid `--token X` (pipe it with `--token-stdin` if a script must).
4. `kinhin config validate`, then `kinhin auth status --account NAME`. A good check means the token reaches the forge and
   the scope is valid.
5. Add the job targeting in the repo's workflow or pipeline (`runs-on` labels, GitLab tags or Buildkite `agents:`; see the
   `kinhin-configure` skill). The job must request every label on the account.
6. If the image was built before this account existed, re-run `kinhin image prepare`. Runner agents are baked in only for
   forges that have a token.
7. Verify with `kinhin doctor`, then trigger a job and watch `kinhin watch`.

## Kinhin Relay (opt-in, experimental)

Only when the user asks for Kinhin Relay. Relay holds the GitHub App and routes jobs to this Mac, so no GitHub token is
needed for them.

1. `kinhin auth relay` (add `--server URL` for a self-hosted Relay, `--no-browser` to print the link). The user approves
   the printed code in the browser; kinhin writes a `kinhin-relay` account named `relay` and keeps the machine token in
   the Keychain.
2. `kinhin relay settings` shows sharing, workspaces, caches and local network; `kinhin relay settings KEY VALUE`
   changes one. `kinhin relay workspaces add NAME` picks where jobs come from.
3. `kinhin status` shows a `relay:` line: connected, paused, running, waiting, or why it stopped (token revoked, another
   program took the machine, or kinhin needs an update).
4. `kinhin relay jobs` lists the last week's Relay jobs; `kinhin relay jobs ID` shows one job's steps and failure log.

## Caveats

- Self-hosted forges need `https://` unless loopback or `allow_insecure_http: true`.
- A repo `.kinhin/config.yml` (or `.kinhin.yml`) is honored only on GitHub, Gitea/Forgejo and GitLab.
- Host mode needs `consent: true` on the route.
- Remove an account with `kinhin auth remove NAME`. `kinhin auth list` shows what is connected.

## More

- [Forge guide](https://github.com/RabinApps/kinhin/blob/main/docs/forges.md)
- [Forge API notes](https://github.com/RabinApps/kinhin/blob/main/docs/forges/README.md)
