---
title: Privacy
description: What kinhin.dev and the kinhin app collect, who handles it, how long it is kept, and how to have it deleted. No analytics, no ads, no tracking cookies.
---

# Privacy

_Last updated December 26, 2026._

This page covers kinhin.dev and the kinhin app. Both are run by Rabin Apps, LLC, which is responsible for the data described here.

:::info[In short]
The site has no analytics, no ads and no tracking cookies. We get your details only when you send them to us: a
message through [Contact](/contact), or a thread you start from the [community](/community) pages. The app sends nothing to us except a
daily check for updates.
:::

## Visiting the site

kinhin.dev runs on Cloudflare. Like any web server, it sees each request's IP address, browser (user agent), the page asked
for and when. Cloudflare keeps request logs for a short time so we can find errors and abuse; we don't use them to follow anyone
across pages or visits, and we don't combine them with anything else.

The site's fonts, images, video and search are served from kinhin.dev itself. No page loads anything from another site, except
the pages listed below that embed GitHub Discussions or the human check on the contact form.

## What your browser keeps

The site stores a few settings in your browser's local storage, which never leave your device:

| Key | What it holds |
| --- | --- |
| `kinhin:theme` | Light or dark, if you picked one. |
| `kinhin:audience` | Which tab you picked where a guide has one per audience. |

Cookies are set only when you sign in with GitHub to post a thread (see below). Clearing your browser's site data removes all of it.

## The contact form

When you send a message from [Contact](/contact), we receive your email address, your message and, if you give them, your name
and a subject. We use them to reply to you and for nothing else.

- **SupDesk** ([supdesk.app](https://supdesk.app/en)) is the help desk we answer from. Your message is stored there, and its
  replies are sent from there by email.
- **Cloudflare Turnstile** checks that a person, not a script, is sending. It runs only on /contact and looks at your browser and
  how it behaves on the page. See [Cloudflare's privacy policy](https://www.cloudflare.com/privacypolicy/).
- Your IP address is used for a moment to limit how many messages one address can send in a minute, and is passed to Turnstile
  for its check. We don't store it.

We keep a conversation for as long as it may help answer you or a follow-up. Ask us to delete it at any time (see
[Your choices](#your-choices)).

## Posting a thread with GitHub

To start a thread on kinhin.dev you sign in with GitHub, through kinhin.dev's own GitHub App. It can only read and write
Discussions in the [RabinApps/kinhin](https://github.com/RabinApps/kinhin) repository. It has no access to your code, other
repositories, email or profile settings.

- GitHub gives the site a token that lasts 8 hours. It is kept only in an encrypted, HttpOnly cookie in your browser
  (`__Host-kinhin_gh`), never on our servers. A short-lived cookie (`__Host-kinhin_oauth`) protects the sign-in itself. Signing
  out deletes both.
- What you post goes to GitHub Discussions under your own GitHub account, exactly as if you had posted on GitHub, and is public.
  Edit or delete it on GitHub at any time. A copy appears on kinhin.dev after the site's next rebuild, and goes away with the
  rebuild after you delete it.

## Comments and reactions (giscus)

The community pages, thread pages, /community/new and blog posts show comments with [giscus](https://giscus.app), which loads from
giscus.app and reads and writes GitHub Discussions. If you sign in to giscus to comment, that sign-in and your comments are
between you, giscus and GitHub; see [giscus's privacy policy](https://github.com/giscus/giscus/blob/main/PRIVACY-POLICY.md) and
[GitHub's privacy statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement).

## The kinhin app

- **Updates:** the macOS app checks `https://kinhin.dev/appcast.xml` once a day for a new version. That request carries your IP
  address and the app's version, like any other request to the site. It sends no information about your Mac or your fleet.
  The Windows app, which is not released yet, will ask GitHub instead, and you will be able to turn that off in Settings.
- **Telemetry:** off by default. When you turn it on, metrics, traces and logs go only to the OpenTelemetry server you configure,
  never to us ([Telemetry](/guide/telemetry)).
- Downloads come from GitHub Releases, npm or Homebrew, under their own privacy policies.

## Your choices

You can ask us what we hold about you, to correct it, or to delete it, through [Contact](/contact). If you are in the EU, the UK
or California, you have these rights by law, and you can also complain to your data protection authority. We don't sell or share
personal data, and we don't use it for advertising.

The site is not meant for children under 13, and we don't knowingly collect their data.

## Changes

When this page changes, we update the date at the top. Its full history is in the
[kinhin repository](https://github.com/RabinApps/kinhin/commits/develop/website/legal/privacy.md).
