import { platformLabel, platformScope, type Platform } from '../../platforms.ts'

/** "Runs on: macOS": the machine kinhin has to run on for a page (`page`) or a section to apply. */
export function PlatformBadge({ platform, page = false }: { platform: Platform; page?: boolean }) {
  const note = [page ? platformScope : '', platform.note ?? ''].filter(Boolean).join(' ')
  return (
    <p className="platform">
      <span className="badge">{platformLabel(platform)}</span>
      {note && <span className="platform-note">{note}</span>}
    </p>
  )
}
