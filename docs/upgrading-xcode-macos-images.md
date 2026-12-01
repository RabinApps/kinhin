# Upgrading Xcode or macOS images

How to move your macOS runners to a new Xcode or macOS version without breaking workflows, and how to try a beta first.

[← Back to README](../README.md)

A macOS runner is a fresh clone of a prepared image, so an upgrade means baking a new image and pointing jobs at it. The one
decision that matters is whether the image keeps its name, because on GitHub the image name is the label a workflow asks for.

## Pick a name that survives upgrades

On a [GitHub scale set](forges/github.md#scale-set-mode-in-kinhin), each named `images:` entry gets a scale set called
`kinhin-<name>`, and that name is the `runs-on:` label. kinhin does not derive the name from the Xcode or macOS version. It is
whatever you typed. If you called the entry `xcode-27`, workflows say `runs-on: kinhin-xcode-27`, and they say it forever.

| You do                                           | Workflows must change? | What is left behind                                            |
| ------------------------------------------------ | ---------------------- | -------------------------------------------------------------- |
| Rebuild the same entry on a new `base_image`     | No                     | Nothing                                                        |
| Add a new entry (`xcode-28`) and move jobs to it | Yes, every `runs-on:`  | The old scale set on GitHub, and the old VM on disk            |
| Rename an entry                                  | Yes, every `runs-on:`  | The old scale set on GitHub, and the old VM on disk            |

Prefer an unversioned name such as `xcode`, so the label stays `kinhin-xcode` and an upgrade is a rebuild. Keep a version in
the name only if you want old and new Xcode side by side on purpose.

> **Renaming strands jobs without an error.** kinhin creates a scale set when an image appears and never deletes one when it
> goes. A job that still asks for the old name matches no scale set that kinhin is listening on, so it stays queued with an empty
> runner name and nothing in the log. Update the workflows before you rename. This is the failure described in
> [Troubleshooting](../website/guide/troubleshooting.md).

## Upgrade a stable image in place

1. **Check disk.** An image is 40-60 GB, more with Xcode, and the bake needs room for a scratch VM next to the old image
   ([Hardware & sizing](hardware.md)). Run `kinhin doctor`.
2. **Point the entry at the new base.** Change `base_image` on the entry, or pick a new base in the app's macOS card:

   ```yaml
   images:
     - name: xcode
       base_image: "ghcr.io/cirruslabs/macos-tahoe-xcode:latest"
   ```

3. **Rebuild it.** `kinhin image prepare --image xcode`, or **Rebuild…** in the app. A changed `base_image` only takes effect
   after a rebuild. The bake runs in a scratch VM and replaces the old image only at the end, so a failed or cancelled bake
   leaves the old image working ([Cancelling a build](runtimes.md#cancelling-a-build)).
4. **Expect derived images to be rebuilt.** Rebuilding an image discards the per-project images derived from it. They are
   created again on the next job that needs them.
5. **Watch one job.** Run a `workflow_dispatch` build on `runs-on: kinhin-xcode` and check `kinhin pipeline` for the VM going
   `ready`, then `busy`.
6. **Pin it.** Run `kinhin image digest <ref>` and set `base_image` to the `@sha256:` reference, so a republished `:latest`
   cannot change your CI. A pin never moves on its own, so repeat steps 2, 3 and 6 for the next upgrade.

Only two macOS VMs run at once ([Scaling](scaling.md#tart-two-macos-vms)), so a rebuild competes with jobs for those slots.
Rebuild when the queue is quiet.

## Try a beta first

kinhin has no beta channel. Its curated base images are all `:latest` tags of released Xcode and macOS versions. You can still
run a beta, safely, as a separate image that only opted-in jobs use:

```yaml
images:
  - name: xcode # stable: runs-on: kinhin-xcode
    base_image: "ghcr.io/cirruslabs/macos-tahoe-xcode@sha256:…"
  - name: xcode-beta # beta: runs-on: kinhin-xcode-beta
    base_image: "<beta image reference>"
```

- **A registry image.** Use a published Cirrus Labs `macos-*` reference. `kinhin doctor` accepts a reference that is a
  curated image, a digest pin of a `ghcr.io/cirruslabs/macos-*` image, or a local VM, and flags anything else. Get the pin with
  `kinhin image digest <ref>`. A mutable tag gets a reproducibility warning.
- **A local VM.** Build a Tart VM from the beta IPSW yourself with Tart ([Tart's documentation](https://tart.run)), then
  set `base_image` to the VM's name. kinhin only bakes the runner agents into it. Creating the VM is outside kinhin.
- **Opt in per workflow.** Add a separate job or workflow on `runs-on: kinhin-xcode-beta`, with `continue-on-error: true` if you
  do not want a beta failure to turn the build red. Nothing on `kinhin-xcode` changes.
- **Use the disk deliberately.** A beta image is a second 40-60 GB image, and it counts against the same two macOS VMs.

When the beta ships, promote it: set the stable entry's `base_image` to the release image, rebuild (as above), re-pin, and
remove the beta entry. Removing an entry leaves its VM on disk (`tart delete xcode-beta`), and its scale set stays on GitHub
unused. Delete the beta workflow first.

## Roll back

- **A bake that failed or was cancelled** left the previous image in place. Nothing to do.
- **A promoted image that misbehaves:** set `base_image` back to the previous digest pin and rebuild. This is why you keep the
  last pin.
- **A stuck queue after any change:** compare each workflow's `runs-on:` with the names `kinhin status` lists. See
  [Troubleshooting](../website/guide/troubleshooting.md).

## Checklist

1. Name the entry without a version, so the label does not change.
2. `kinhin doctor`, then check disk.
3. Change `base_image`, run `kinhin image prepare --image NAME`.
4. Run one `workflow_dispatch` job and confirm `ready` to `busy`.
5. `kinhin image digest`, pin the new image.
6. For a beta, use a second entry and opt-in jobs only. Promote it when it ships.
