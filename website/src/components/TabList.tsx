'use client'
import { useEffect, useRef, useState } from 'react'

export interface Tab {
  /** Matches the panel's `data-which`; the panel's id is `panel-<which>`. */
  which: string
  label: string
  /** The button's id, which opens the tab when it is the page's #hash. */
  id: string
  /** Tabs in different lists with the same `sync` key in a `group` switch together. Defaults to `which`. */
  sync?: string
}

/**
 * The tab buttons of a tab switch, the first one open. The panels are server-rendered next to it (see AudienceTabs), so their
 * content never travels through a client component: this only toggles the `hidden` attribute of the `[data-which]` elements in the
 * closest `[data-tabs]`. With `remember`, the choice is kept in localStorage under that key.
 */
export function TabList({ tabs, label, remember, group, initial }: { tabs: Tab[]; label: string; remember?: string; group?: string; initial?: string }) {
  const ref = useRef<HTMLDivElement>(null)
  const [which, setWhich] = useState(tabs.some((t) => t.which === initial) ? (initial as string) : tabs[0].which)

  useEffect(() => {
    try {
      const saved = remember && localStorage.getItem(remember)
      if (tabs.some((t) => t.which === saved)) setWhich(saved as string)
    } catch {}
    const linked = tabs.find((t) => location.hash === `#${t.id}`)
    if (linked) setWhich(linked.which)
    // Once, when the page opens.
  }, [])

  useEffect(() => {
    const box = ref.current?.closest('[data-tabs]')
    // Only this list's own panels: a list nested inside a panel switches its own.
    box?.querySelectorAll<HTMLElement>('[data-which]').forEach((p) => {
      if (p.closest('[data-tabs]') === box) p.hidden = p.dataset.which !== which
    })
  }, [which])

  // Every TabList in a group shows the same choice: a pick here picks the matching tab in each other list.
  useEffect(() => {
    if (!group) return
    const onPick = (e: Event) => {
      const d = (e as CustomEvent<{ group: string; key: string; from?: Element | null }>).detail
      if (d.group !== group || d.from === ref.current) return
      const t = tabs.find((x) => (x.sync ?? x.which) === d.key)
      if (t) setWhich(t.which)
    }
    window.addEventListener('kinhin:tabs', onPick)
    return () => window.removeEventListener('kinhin:tabs', onPick)
  }, [group])

  const pick = (w: string) => {
    setWhich(w)
    try {
      if (remember) localStorage.setItem(remember, w)
    } catch {}
    const t = tabs.find((x) => x.which === w)
    if (group && t) window.dispatchEvent(new CustomEvent('kinhin:tabs', { detail: { group, key: t.sync ?? t.which, from: ref.current } }))
  }

  return (
    <div
      ref={ref}
      className="tabs-list"
      role="tablist"
      aria-label={label}
      onKeyDown={(e) => {
        // ARIA tabs: arrows (and Home/End) move between tabs and select them.
        const i = tabs.findIndex((t) => t.which === which)
        const to = { ArrowRight: (i + 1) % tabs.length, ArrowLeft: (i + tabs.length - 1) % tabs.length, Home: 0, End: tabs.length - 1 }[e.key]
        if (to === undefined) return
        e.preventDefault()
        pick(tabs[to].which)
        requestAnimationFrame(() => document.getElementById(tabs[to].id)?.focus())
      }}
    >
      {tabs.map((t) => (
        <button
          key={t.which}
          type="button"
          role="tab"
          aria-selected={which === t.which}
          aria-controls={`panel-${t.which}`}
          tabIndex={which === t.which ? 0 : -1}
          className={which === t.which ? 'on' : ''}
          onClick={() => pick(t.which)}
          id={t.id}
        >
          {t.label}
        </button>
      ))}
    </div>
  )
}
