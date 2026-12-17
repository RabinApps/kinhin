'use client'
import { lazy, Suspense, useEffect, useRef, useState } from 'react'

// The viewer is a separate chunk, fetched on first hover, focus or click of "Expand".
// React.lazy, not next/dynamic, for the reason in Search.tsx.
const loadViewer = () => import('./DiagramViewer').then((m) => ({ default: m.Viewer }))
const Viewer = lazy(loadViewer)

/**
 * Expand, and a class that lets the links move for a few seconds each time the diagram comes into view (see .dg-run). Jobs keep
 * moving while the diagram is on screen, so a diagram that has them gets a Pause button too.
 */
export function DiagramControls({ title, moving }: { title: string; moving: boolean }) {
  const button = useRef<HTMLButtonElement>(null)
  const [svg, setSvg] = useState('')
  const [paused, setPaused] = useState(false)

  useEffect(() => {
    const figure = button.current?.closest('figure')
    if (!figure || !('IntersectionObserver' in window)) return
    const io = new IntersectionObserver(([e]) => figure.classList.toggle('dg-run', e.isIntersecting), { threshold: 0.4 })
    io.observe(figure)
    return () => io.disconnect()
  }, [])

  /** The drawing on screen now: the others are display: none. */
  const open = () => {
    const shown = [...(button.current?.closest('figure')?.querySelectorAll<HTMLElement>('.dg-drawing') ?? [])].find((d) => d.offsetParent)
    if (shown) setSvg(shown.innerHTML)
  }
  return (
    <span className="dg-controls">
      {moving && <button type="button" className="dg-expand dg-pause" aria-label={`${paused ? 'Play' : 'Pause'} the moving jobs`} data-paused={paused} onClick={() => setPaused(!paused)}>{paused ? 'Play' : 'Pause'}</button>}
      <button ref={button} type="button" className="dg-expand" aria-label={`Expand diagram: ${title}`} onClick={open} onPointerEnter={() => void loadViewer()} onFocus={() => void loadViewer()}>
        Expand
      </button>
      {svg && <Suspense><Viewer svg={svg} title={title} onClose={() => setSvg('')} /></Suspense>}
    </span>
  )
}
