import type { Metadata } from 'next'
import { notFound } from 'next/navigation'
import { type CategoryKey, categoryBySlug, community } from '../../../../community.config.ts'
import { CategoryList } from '../../../components/CategoryList'
import { DiscussionThread } from '../../../components/DiscussionThread'
import { discussionNumbers, getDiscussion, getManifest } from '../../../lib/content'
import { DOCS_VERSION, canonical, metaDescription, metaTitle, ogImage } from '../../../lib/seo'

/**
 * /community/<number> and /community/<category>: one segment, since Next cannot give a number and a slug their own routes
 * at the same level. A number is a GitHub Discussions thread (its opening post read at build time, its replies in giscus);
 * a category slug lists every thread the build read in it. Only threads the build read have a page: a new one arrives with
 * the next deploy, which a discussion event triggers (.github/workflows/community-rebuild.yml). A release snapshot reads no
 * threads, so it has the category pages only, each linking to GitHub.
 */
export const dynamicParams = false

export function generateStaticParams() {
  const slugs = Object.values(community.categories).map((c) => ({ slug: c.slug }))
  return [...discussionNumbers().map((n) => ({ slug: String(n) })), ...slugs]
}

type Props = { params: Promise<{ slug: string }> }

const isNumber = (slug: string) => /^\d+$/.test(slug)
const categoryName = (key: string) => community.categories[key as CategoryKey]?.name ?? 'Discussions'
const social = (title: string, description: string, url: string, type: 'article' | 'website', publishedTime?: string): Metadata => ({
  title,
  description,
  ...(DOCS_VERSION ? { robots: { index: false, follow: true } } : {}),
  alternates: { canonical: url },
  openGraph: { type, siteName: 'kinhin', locale: 'en_US', title, description, url, images: [ogImage], ...(publishedTime ? { publishedTime } : {}) },
  twitter: { card: 'summary_large_image', title, description, images: [ogImage.url] },
})

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  const { slug } = await params
  if (isNumber(slug)) {
    const d = getDiscussion(Number(slug))
    if (!d) return {}
    const description = metaDescription(d.meta.description || `A ${categoryName(d.meta.category)} thread on kinhin's GitHub Discussions.`)
    return social(metaTitle(d.meta.title), description, canonical(`community/${d.meta.number}`), 'article', d.meta.createdAt)
  }
  const key = categoryBySlug(slug)
  if (!key) return {}
  const c = community.categories[key]
  return social(metaTitle(`${c.title}: community`), metaDescription(c.text), canonical(`community/${c.slug}`), 'website')
}

export default async function Page({ params }: Props) {
  const { slug } = await params
  if (isNumber(slug)) {
    const d = getDiscussion(Number(slug))
    if (!d) notFound()
    return (
      <div className="plain-shell">
        <DiscussionThread meta={d.meta} tree={d.tree} />
      </div>
    )
  }
  const key = categoryBySlug(slug)
  if (!key) notFound()
  const threads = getManifest().community?.threads
  return (
    <div className="plain-shell">
      <CategoryList category={community.categories[key]} threads={threads ? (threads[key] ?? []) : null} />
    </div>
  )
}
