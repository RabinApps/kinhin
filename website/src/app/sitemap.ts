import type { MetadataRoute } from 'next'
import { siteURL } from '../../site.config.ts'
import { discussionNumbers, getManifest } from '../lib/content'

export const dynamic = 'force-static'

export default function sitemap(): MetadataRoute.Sitemap {
  // Like the VitePress sitemap it replaces: one <loc> per published page, nothing else (no lastmod, changefreq or priority).
  // /community, its thread pages and /contact are app routes, not content pages, so they are added by hand.
  return [
    ...getManifest().pages.map((p) => ({ url: `${siteURL}/${p.route}` })),
    { url: `${siteURL}/community` },
    ...discussionNumbers().map((n) => ({ url: `${siteURL}/community/${n}` })),
    { url: `${siteURL}/contact` },
  ]
}
