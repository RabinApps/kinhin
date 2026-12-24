import type { ReactNode } from 'react'
import { TabList } from './TabList'

const tabs = [
  { which: 'human', label: 'From the terminal', id: 'tab-human' },
  { which: 'agent', label: 'With an AI agent', id: 'with-an-ai-agent' },
]

/** "Do it yourself" / "Hand it to an AI agent": both panels are in the HTML (server-rendered); TabList shows one. */
export function AudienceTabs({ children }: { children: ReactNode }) {
  return (
    <div className="tabs" data-tabs>
      <TabList tabs={tabs} label="How to do this" remember="kinhin:audience" />
      {children}
    </div>
  )
}
