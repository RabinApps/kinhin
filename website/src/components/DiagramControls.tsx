'use client'
import dynamic from 'next/dynamic'
import { useEffect, useRef, useState } from 'react'

// The viewer is a separate chunk, fetched on first hover, focus or click of "Expand".
const loadViewer = () => import('./DiagramViewer').then((m) => m.Viewer)
const Viewer = dynamic(loadViewer, { ssr: false })

/** Expand, and a class that lets the links move for a few seconds each time the diagram comes into view (see .dg-run). */
export function DiagramControls({ title }: { title: string }) {
  const button = useRef<HTMLButtonElement>(null)
  const [svg, setSvg] = useState('')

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
    <>
      <button ref={button} type="button" className="dg-expand" aria-label={`Expand diagram: ${title}`} onClick={open} onPointerEnter={() => void loadViewer()} onFocus={() => void loadViewer()}>
        Expand
      </button>
      {svg && <Viewer svg={svg} title={title} onClose={() => setSvg('')} />}
    </>
  )
}
