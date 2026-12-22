import type { MetadataRoute } from 'next'
import { community } from '../../community.config.ts'
import { siteURL, staticRoutes } from '../../site.config.ts'
import { discussionNumbers, getManifest } from '../lib/content'

export const dynamic = 'force-static'

export default function sitemap(): MetadataRoute.Sitemap {
  // Like the VitePress sitemap it replaces: one <loc> per published page, nothing else (no lastmod, changefreq or priority).
  const pages = getManifest().pages.map((p) => ({ url: `${siteURL}/${p.route}` }))
  const staticPages = staticRoutes.map((route) => ({ url: `${siteURL}/${route}` }))
  // A page per Discussions category, and per thread the build read. (/community/new is a form: not listed.)
  const categories = Object.values(community.categories).map((c) => ({ url: `${siteURL}/community/${c.slug}` }))
  const threads = discussionNumbers().map((n) => ({ url: `${siteURL}/community/${n}` }))
  return [...pages, ...staticPages, ...categories, ...threads]
}
