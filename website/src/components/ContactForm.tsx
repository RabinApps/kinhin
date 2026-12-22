'use client'
import { useEffect, useRef } from 'react'
import { community } from '../../site.config.ts'

/**
 * SupDesk's contact form: its embed.js puts an iframe right after its own <script>, so the script goes in this box. The frame
 * should grow to its content (`supdesk:height`), but today it reports the starting height back, so that starting height has
 * to fit the whole form, human check and Send button included.
 */
const FORM_HEIGHT = 640
export function ContactForm() {
  const box = useRef<HTMLDivElement>(null)
  useEffect(() => {
    const el = box.current
    if (!el) return
    const s = document.createElement('script')
    s.src = `${community.supdesk}/embed.js`
    s.async = true
    s.setAttribute('data-supdesk', 'contact')
    s.setAttribute('data-title', 'Contact Kinhin')
    s.setAttribute('data-height', String(FORM_HEIGHT))
    el.appendChild(s)
    return () => el.replaceChildren()
  }, [])
  return (
    <div ref={box} className="contact-form">
      <noscript>
        <iframe src={`${community.supdesk}/embed/contact`} width="100%" height={FORM_HEIGHT} style={{ border: 0 }} title="Contact Kinhin" />
      </noscript>
    </div>
  )
}
