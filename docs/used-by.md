# Who uses kinhin

A short, hand-picked list of companies and projects that run their CI on kinhin. It appears on the website.

[← Back to README](../README.md)

## Projects

- [SupDesk](https://supdesk.app) — feedback and support console for solo founders, devs and small teams
- [trimtest](https://trimtest.dev) — run only the tests a change can reach, across languages

## Add your project

Open a pull request against `main` that adds one line to the `contributors` list in
[`website/src/data/sponsors.ts`](https://github.com/RabinApps/kinhin/blob/main/website/src/data/sponsors.ts):

```ts
{ sponsor: null, project: { name: "Your Project", url: "https://your-project.example", blurb: "What you build with kinhin." } },
```

- `name`: your project or company name.
- `url`: your own site.
- `blurb`: one short sentence about how you use kinhin.

A maintainer checks the link and the wording, then merges. The list updates with the next site build.

### Add your logo

A project with a logo also appears under "Used by" on the home page. In the same pull request:

1. Save two versions of your logo as PNG files with a transparent background, 84 pixels tall, in
   [`website/public/used-by/`](https://github.com/RabinApps/kinhin/tree/main/website/public/used-by): one for light pages
   and one for dark pages.
2. Add `logo` to your project's entry. `width` is the width of your file divided by 3, because the site shows the logo 28
   pixels tall:

```ts
logo: { onLight: "/used-by/your-project-on-light.png", onDark: "/used-by/your-project-on-dark.png", width: 145 },
```

To support the project as a company, see [Support & sponsors](support.md#become-a-sponsor).
