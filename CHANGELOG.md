# Changelog

## Unreleased

<!-- changelog: entries for the next release go here -->

**Changed**

- On phones the docs navigation opens as a drawer over the page from the left — from the right in right-to-left locales — with a scrim and a close button in its top corner, instead of opening above the article (where it was out of sight once you had scrolled down). While it is open the page behind it neither scrolls nor takes the keyboard: Tab stays within the drawer, Escape, the close button and the scrim close it, and the keyboard goes back to the ☰ bar. That bar and the site header stay visible over the drawer, and the main menu opens above them both.
- The website is rebuilt: a new design on Next.js, served from Cloudflare Workers. Every page is also available as markdown (`<page>.md`, `Accept: text/markdown`, `llms.txt`), release docs stay under `/<tag>/`, and the old `.html` URLs redirect to the clean ones. See [contributing](CONTRIBUTING.md#website-tests).

**Added**

- A `container.pools` entry takes `default: true`, so you can name the pool that takes the container jobs no pool's labels claim and the instances whose pool is unknown, instead of leaving that to the pool with the fewest labels (which could be a small Android or Rosetta pool and catch generic Linux jobs). Pools with no mark behave exactly as before; two marked pools are rejected with the fix. A pool that is `enabled: false` never takes the unclaimed jobs, whichever way it would have been chosen: the fallback runs among the pools that take jobs, and the mark of an off pool applies again when it comes back on. There is no `default_pool:` key (the mark sits on the pool, so an older spelling of it is refused as unknown). The app's container pool cards and Add / Edit sheet have a **Default** checkbox that sets and clears the mark, a card says whether a pool takes the unmatched jobs by the mark or by having the fewest labels, and a pool that is turned off says **Off** (its mark waits until it is back on). See [Several container pools](docs/runtimes.md#several-container-pools) ([#170](https://github.com/RabinApps/kinhin/issues/170)).

**Fixed**

- Current jobs no longer stay empty while a scale-set container is busy: the forge read every in-progress job but filtered them by the fleet's labels, and a scale-set job only carries the scale-set name.

**Upgrading**

- There is no breaking change, and no config change is needed.
- `image_updates.mode` is `notify` by default. Once a day kinhin makes one anonymous registry request per image that has a
  tag as its `base_image`, and raises an `image-update` warning (and an alert, if you have webhooks) when a newer one exists.
  Set `image_updates: { mode: off }` to stop it, or pin a `base_image` to a digest to leave that image alone. Images baked
  before this release take the registry's current digest as their baseline on the first check and flag nothing.
- Update from beta 7 in the app, or install over it when no jobs are running. Updating restarts the daemon onto the new
  build and interrupts its running jobs, so update when the fleet is idle.