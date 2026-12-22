import Link from 'next/link'
import { Fragment, type ReactNode } from 'react'
import type { Setup } from '../lib/content'
import { TabList } from './TabList'

/** A long URL may wrap after a slash, and copies as it was. */
const slashes = (line: string) => line.split(/(?<=\w\/)/).map((part, i) => <Fragment key={i}>{i > 0 && <wbr />}{part}</Fragment>)

function Line({ line }: { line: string }) {
  if (line.startsWith('✓ ')) return <em>{line}</em>
  if (line.startsWith('# ')) return <span className="comment">{line}{'\n'}</span>
  return <span className="cmd"><b>{line[0]}</b> {slashes(line.slice(2))}{'\n'}</span>
}

/** The home page's install commands, one tab per system. Every tab is in the HTML; TabList shows one. */
export function InstallTerminal({ setups, bold }: { setups: Setup[]; bold: (text: string) => ReactNode }) {
  const tabs = setups.map((s) => {
    const which = `setup-${s.name.toLowerCase()}`
    return { which, label: s.name, id: `tab-${which}`, sync: s.sync ?? s.name.toLowerCase() }
  })
  return (
    <div data-tabs>
      <div className="terminal">
        <div className="terminal-bar"><i /><i /><i /><TabList tabs={tabs} label="Your system" group="platform" /></div>
        {setups.map((s, i) => (
          <div key={s.name} data-which={tabs[i].which} id={`panel-${tabs[i].which}`} role="tabpanel" aria-labelledby={tabs[i].id} tabIndex={0} hidden={i > 0}>
            <pre>{s.lines.map((l, j) => <Line key={j} line={l} />)}</pre>
          </div>
        ))}
      </div>
      {setups.map((s, i) => s.note && (
        <p key={s.name} className="install-note" data-which={tabs[i].which} hidden={i > 0}>
          {bold(s.note.text)} <Link href={s.note.link}>{s.note.linkText} →</Link>
        </p>
      ))}
    </div>
  )
}
