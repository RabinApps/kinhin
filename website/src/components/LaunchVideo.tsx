import { existsSync } from 'node:fs'
import path from 'node:path'
import { withBase } from '../lib/base'
import { DOCS_VERSION } from '../lib/seo'

/**
 * The launch video is an optional drop-in: launch.mp4, launch.webm and launch-poster.png in website/public/ (see
 * docs/making-a-video.md). The build leaves the section out when the file is missing, and in a release snapshot, which is
 * published without videos, so it never renders a broken player and nothing moves when it loads.
 */
export function LaunchVideo() {
  if (DOCS_VERSION || !existsSync(path.join(process.cwd(), 'public', 'launch.mp4'))) return null
  return (
    <section className="section video" aria-labelledby="video-h">
      <p className="kicker">{'// LAUNCH VIDEO'}</p>
      <h2 id="video-h" className="section-h">Rebuilt from your repo, every release.</h2>
      <div className="video-frame">
        <video controls loop playsInline preload="metadata" poster={withBase('/launch-poster.png')}>
          <source src={withBase('/launch.webm')} type="video/webm" />
          <source src={withBase('/launch.mp4')} type="video/mp4" />
          <a href={withBase('/launch.mp4')}>Watch the kinhin video</a>
        </video>
      </div>
    </section>
  )
}
