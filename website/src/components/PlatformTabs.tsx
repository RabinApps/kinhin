import { Children, cloneElement, isValidElement, type ReactElement, type ReactNode } from 'react'
import { TabList, type Tab } from './TabList'

export interface PlatformPanelProps {
  /** The tab's key within this list. */
  which: string
  /** The tab's button text. */
  label: string
  /** The install-tab key this tab follows (`macos`, `linux` or `wsl`), so the install tabs and this list switch together. */
  sync?: string
  hidden?: boolean
  children?: ReactNode
}

/** One system's drawing in a PlatformTabs. */
export function PlatformPanel({ which, label: _label, sync: _sync, hidden, children }: PlatformPanelProps) {
  return (
    <div data-which={`platform-${which}`} id={`panel-platform-${which}`} role="tabpanel" aria-labelledby={`tab-platform-${which}`} hidden={hidden}>
      {children}
    </div>
  )
}

/**
 * A drawing per system, switched with the install tabs (the `platform` group). Every panel is in the HTML; TabList shows one.
 * Used by the homepage and by any page that writes `:::platform-tabs` with `:::platform{which label sync}` panels.
 */
export function PlatformTabs({ label = 'Your machine', children }: { label?: string; children: ReactNode }) {
  const panels = Children.toArray(children).filter(isValidElement) as ReactElement<PlatformPanelProps>[]
  const tabs: Tab[] = panels.map((p) => ({ which: `platform-${p.props.which}`, label: p.props.label, id: `tab-platform-${p.props.which}`, sync: p.props.sync }))
  return (
    <div data-tabs className="platform-tabs">
      <TabList tabs={tabs} label={label} group="platform" />
      {panels.map((p, i) => cloneElement(p, { hidden: i > 0 }))}
    </div>
  )
}
