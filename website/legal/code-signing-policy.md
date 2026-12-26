---
title: Code signing policy
description: How kinhin's releases are built and signed, who can change the code and who approves a signature, and what the signed Windows app sends over the network.
---

# Code signing policy

_Last updated December 26, 2026._

This page says which kinhin files are signed, by whom, and who approves each signature.

:::warning[Windows signing is not active yet]
No release has a Windows app yet, and no Windows file is signed. We plan to apply to the
[SignPath Foundation](https://signpath.org), which signs open-source projects for free. The parts about Windows below take effect if it
accepts kinhin. Until then, treat any file that claims to be a signed kinhin for Windows as not ours.
:::

## What is signed

| Files | Signed with |
| --- | --- |
| macOS app and command line tool | Developer ID certificate of Rabin Apps, LLC, and notarized by Apple |
| List of a release's files (`checksums.txt`), since v0.0.1-beta-10 | kinhin's own Ed25519 key |
| Windows installer and the kinhin programs in it | Nothing yet. Planned: a certificate of the SignPath Foundation |

[How updates and installs are verified](/guide/install#how-updates-and-installs-are-verified) says how to check the first two.

## Windows

Once SignPath accepts kinhin, this applies to every signed Windows release:

> Free code signing provided by [SignPath.io](https://signpath.io), certificate by [SignPath Foundation](https://signpath.org).

- Windows then shows **SignPath Foundation** as the publisher, because the certificate is theirs.
- Only files built by GitHub Actions from the public [RabinApps/kinhin](https://github.com/RabinApps/kinhin) repository are signed, never
  a file built on somebody's own computer.
- We sign only kinhin's own programs and its installer. Libraries from others that come with it keep the signature they have, or none.
- A person approves every signature by hand, for each release.

## Who does what

| Role | Who | What they do |
| --- | --- | --- |
| Committer and reviewer | [Alexander Rabin](https://github.com/alexrabin) | Changes the code, and reviews changes from everyone else before they are merged |
| Approver | [Alexander Rabin](https://github.com/alexrabin) | Approves each request to sign a release |

Everyone in these roles must use multi-factor authentication for GitHub and for SignPath.

## Privacy

kinhin connects to the forges, registries and other servers that you set it up with. It sends us no data about your machine, your
jobs or your fleet, and [telemetry](/guide/telemetry) is off unless you turn it on.

By itself, the app only checks for a new version, once a day. On Windows it will ask GitHub, which sees your IP address as with any
download. You will be able to turn this off with **Check for updates automatically** in Settings. More is on [Privacy](/privacy#the-kinhin-app).

## Report a problem

If a signed kinhin file looks wrong, or you think that a signature was misused, write to
[security@rabinapps.com](mailto:security@rabinapps.com), as [SECURITY.md](https://github.com/RabinApps/kinhin/blob/develop/SECURITY.md)
describes.

## Changes

When this page changes, we update the date at the top. Its full history is in the
[kinhin repository](https://github.com/RabinApps/kinhin/commits/develop/website/legal/code-signing-policy.md).
