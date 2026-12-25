# Making kinhin's demo video

How kinhin makes its own launch video and demos: a debug build replays a scripted fleet (jobs arrive, instances clone,
boot, run and are deleted, one fails and its retry passes) while you screen-record the real app. This page is for people
working on kinhin. To make videos of **your own product**, see [Add videos to your project](videos-for-your-project.md): the
project file, scene types, adapters, captions, music and the `.kinhin/videos/` folder are documented there.

[← Back to README](../README.md) · [Contributing](../CONTRIBUTING.md) · [The app](app.md) · [Add videos to your project](videos-for-your-project.md)

## The pieces

A video is a list of scenes (see [The project file](video-config.md#the-project-file)). Each scene is either a
**canvas scene** drawn by Motion Canvas (title, statement, queue, parallel, map, outro) or a **clip scene** around a
recording of your product: its app, a terminal, or a browser session. Canvas text wraps on whole words and shrinks to fit its box, and each slide has a character limit (title 40, subtitle 60, statement 90, sub 80, outro line 90, url 60, facts 100 joined, steps 60 each, compare titles 40 and items 60); a longer one fails the build and names the prop. Everything that is specific to one product lives in an
[adapter](video-adapters.md#the-adapter-folder) (`video/adapters/<name>/` in this repository); the pipeline never mentions a product. Browser clips need
no Mac, no desktop session and no permission grant, so they are the easy path for anything that runs in a browser (a
`device` scene with `"frame": "window"` and a clip recorded by `record-web.sh`).

| Piece | What it is | Where |
|---|---|---|
| Adapter | One product's recorders, tape and committed clips; kinhin's is `video/adapters/kinhin/`, a starting point is `adapters/template/` | `video/adapters/<name>/` |
| Demo fleet (kinhin) | A debug-only `FleetServing` that replays a script; touches no config, Keychain, daemon or forge | `Sources/kinhin-app/Demo/` |
| App clip | A screen recording of the product's window, from the adapter's `record-app.sh` (kinhin's: `kinhin video record` on a Mac, or in a throwaway Tart VM) | `video/adapters/kinhin/record-app.sh`, `record-app-in-tart.sh` |
| App clip of the Flutter app | The same demo in the app that will replace the Swift one, recorded on Linux without a desktop. Not in the launch video yet: see [The Flutter app's clip](#the-flutter-apps-clip) | `video/adapters/kinhin/record-app-flutter.sh` |
| Browser clip | Scripted Playwright session, in a container or locally; an adapter clip of kind `browser` | `video/sources/web/`, `video/adapters/<name>/scenarios/`, `video/scripts/record-web.sh` |
| Terminal clip | A [VHS](https://github.com/charmbracelet/vhs) tape, recorded in four variants by `scripts/record-terminal.sh` (kinhin's runs the real CLI from a debug build in a throwaway support dir and hides the empty-config lines) | `video/adapters/kinhin/terminal/*.tape` |
| Canvas scenes | [Motion Canvas](https://motioncanvas.io) (MIT), themed and sized by the project file | `video/src/` |
| Build | Voice, retime, render, frame, mix, captions | `video/scripts/build.sh` |

Motion Canvas rather than Remotion because Remotion's license requires a paid company license above three employees.
Run `video/scripts/doctor.sh` to see which tools this machine is missing.

## Screenshots as a scene

A `device` scene can show still screenshots instead of a recording. Put the PNG paths in `props.screens` (relative to `video/`),
and the scene becomes a cross-fading slideshow of its own length. Each image is held for `props.hold` seconds (default 2.5):

```json
{
  "id": "screens",
  "type": "device",
  "props": {
    "screens": ["screens/mobile/en-US/iPhone 17e-01-home.png", "screens/mobile/fr-FR/iPhone 17e-01-home.png"],
    "hold": 3.5
  },
  "minLength": 8,
  "narration": "Store screenshots from the same repo, in every language."
}
```

`{platform}` in a path becomes the platform of the look (`--platform ios|android`, default ios), so one project can show either
platform's screenshots. The screens sit in a phone frame drawn by ffmpeg (`props.frame`: `iphone`, `android` or `none`; it
follows the platform by default). The frame has no device artwork, so it is safe to publish.

It is opt-in: a scene without `props.screens` is built as before. A project that uses screenshots does not need an adapter
for that scene. The slideshow code is `video/scripts/slideshow.mjs`, called from `video/scripts/frames.mjs`.

## Run the demo app (the kinhin adapter)

```bash
KINHIN_SUPPORT_DIR=$(mktemp -d) KINHIN_DEMO=launch scripts/dev-run.sh --env-tokens
```

`KINHIN_DEMO` takes a built-in script name (`launch`) or the path to a JSON script. It only works in debug builds, so
a release build can never be switched into demo mode. The temp support directory and `--env-tokens` keep the run away
from your real config and Keychain.

## Write a demo script

A script is a looping timeline. Copy `video/adapters/kinhin/demos/example.json` and edit it:

```json
{
  "period": 30,
  "capacity": 2,
  "jobs": [
    { "repo": "acme/api", "account": "github", "runtime": "docker", "workflow": "CI",
      "arrive": 1, "start": 2, "run": 8, "fails": false }
  ]
}
```

- `period`: seconds before the script loops. `capacity`: concurrent instance slots shown.
- `arrive`: when the job enters the queue. `start`: when a slot claims it (keep `start` at or after `arrive`; a gap
  is time spent queued). `run`: seconds the job is busy. `fails` (optional): the instance goes `failed`, raises an
  alert, then is deleted.
- `account` is a forge id (`github`, `gitlab`, `gitea`, `forgejo`). `runtime` is `tart`, `appleContainer`, `docker`
  or `host`; it sets how long clone, boot and registration take.
- The app rejects a script that cannot play (job ends after the loop, `start` before `arrive`, unknown forge) and
  logs why. Keep concurrent instances at or below `capacity`.

Built-in scripts live in `DemoTimeline.builtIn`; add one there when a script should ship with the debug app.

## Review the scenes before you add them

Before you add or keep a scene in the launch video's `video/script/launch.json`, ask whether it can be part of a scene
that already exists. A second scene that shows what the first one showed is noise, and on a 60-second cut it costs
seconds the other features need.

1. **List each scene's one claim.** Write one line per scene: what it tells the viewer. Two scenes with the same line
   are one scene.
2. **Check the neighbours.** Watch the frames before and after each scene. A scene that repeats the one before it, or
   a tab or panel that flashes a fact a later scene shows in full, is a merge candidate.
3. **Merge before you add.** Put both facts in one picture, not a sequence of slides. The launch cut's forges and
   platforms were one scene's worth of facts; they are one shot now, the homepage's own fleet diagram. Capacity, tasks
   and toolchains were three diagrams; they are three rows of one list.
4. **Check the merged layout.** For a drawn diagram, lay the nodes on a grid and check for overlaps and lines that cross
   cards before you build (a build takes about seven minutes). Fixed-size cards with text that shrinks to fit keep the
   layout stable.
5. **Recount the length.** After a merge, check the timeline total still fits the target (the launch cut: 45 seconds)
   with `node scripts/video-ci.mjs verify out`.

## The launch cut

`video/script/launch.json` is 45 seconds in seven scenes, each with one claim:

| Scene | Type | Its one claim |
|---|---|---|
| `hook` | `iso` | CI jobs wait in line for one runner; kinhin starts a fresh VM for every job |
| `title` | `title` | The name and the promise: your machine is your CI |
| `app` | `device` | It is a real app: the Fleet screen with jobs running |
| `forges` | `device` | Seven forges in, macOS and Linux out: the homepage's fleet diagram, recorded |
| `more` | `steps` | Capacity, scheduled tasks and toolchains are handled |
| `install` | `code` | One line installs it, the same on macOS and Linux |
| `outro` | `outro` | Where to get it |

- **It is cut to the music.** The track is 120 bpm, so a beat is half a second. Every scene's `minLength` is a whole
  number of seconds, every cue's `at` is a multiple of 0.5, and the drawn scenes time their motion with `beats()`
  (`video/src/stage.ts`). A unit test checks the script's side of this. Keep each scene's narration short enough to end
  0.8 seconds (`tail`) before the scene does, or the scene grows past its whole second.
- **The narration adds to the slide.** It does not read the slide's text aloud.
- **A blue dot is a CI job.** The `hook` scene labels the dots; keep that label if you change the scene.
- **The `forges` scene is the site itself.** `video/adapters/kinhin/scenarios/fleet-diagram.json` records the homepage's
  hero in the dark look and clicks the Linux tab. To record it again after the homepage changes:

  ```bash
  (cd website && npm ci && npm run build && npx next start -p 4173) &
  BASE_URL=http://host.docker.internal:4173 video/scripts/record-web.sh --scenario adapters/kinhin/scenarios/fleet-diagram.json --out raw/kinhin/fleet-diagram.webm --runner docker
  ffmpeg -ss 3.867 -t 10 -i video/raw/kinhin/fleet-diagram.webm -vf "crop=758:795:962:210,drawbox=x=0:y=678:w=758:h=117:color=0x070b13:t=fill:enable='gte(t,3.99)',scale=1030:1080:flags=lanczos,fps=30" -an -c:v libx264 -crf 18 -preset slow -pix_fmt yuv420p -movflags +faststart video/adapters/kinhin/reference/fleet-diagram.mp4
  rm video/raw/kinhin/fleet-diagram.webm
  mv video/adapters/kinhin/reference/fleet-diagram.mp4 /tmp/fleet-hard.mp4
  ffmpeg -i /tmp/fleet-hard.mp4 -filter_complex "[0:v]split[a][b];[a]trim=0:4,setpts=PTS-STARTPTS,tpad=stop_mode=clone:stop_duration=0.25[a1];[b]trim=start=4,setpts=PTS-STARTPTS[b1];[a1][b1]xfade=transition=fade:duration=0.5:offset=3.75,fps=30[v]" -map "[v]" -an -c:v libx264 -crf 18 -preset slow -pix_fmt yuv420p -movflags +faststart video/adapters/kinhin/reference/fleet-diagram.mp4
  ```

  The `crop` keeps only the diagram, and the `drawbox` covers the site's text that moves up under the shorter Linux
  drawing, so nothing else of the page is in shot. Check both against a frame of your take if the page's layout changed.
  The last command turns the tab's hard switch into a half-second crossfade centred on 4 seconds.
  The scenario parks the pointer on the tabs row, above the crop, so it never crosses the drawing.
  The `-ss` value cuts the page load off and puts the tab click 4 seconds into the clip, on the beat with the
  narration's second cue: find the click in your take and subtract 4. Remove the raw take afterwards, because a build
  prefers a recording in `raw/` to the trimmed reference clip.

## Record

On a Mac with a desktop: `video/adapters/kinhin/record-app.sh` (needs Screen Recording permission for your terminal once, and
Accessibility if you want it to resize the window). Run it directly in a terminal: piping its output (`| tail`) removes the
TTY that `scripts/dev-run.sh` insists on. The debug app's process and window are named `kinhin-app`. It is recorded in the light appearance
whatever the system uses. Leave the window alone during a take: a click changes what is recorded.

No spare desktop, or you want a clean repeatable one? `video/adapters/kinhin/record-app-in-tart.sh` records inside a throwaway
Tart VM. The guest runs the same `record-app.sh`, which captures the window with `kinhin video record`, so the pointer is left out
of the take whichever mode you use; the guest needs Screen Recording granted once.

- `--gui`: a VM window on your Mac; the guest has a real desktop session.
- `--vnc`: the same desktop with no window; connect with Screen Sharing.
- `--headless`: no desktop, so no recording. It runs the demo unit tests and renders the offscreen UI captures
  (`scripts/capture-ui.sh`) instead.

Both set `KINHIN_DEMO` the same way (`KINHIN_DEMO=path/in/repo.json video/adapters/kinhin/record-app.sh`). The pointer is
left out of the take, so no cursor smoothing is needed; for auto-zoom, run the raw take through an editor such as
OpenScreen or Screenize.

## The Flutter app's clip

The shipped app is the Swift one, and so is the app in the launch video. The clip of the Flutter app (`app/`) that will replace it is
the adapter's clip `app-flutter`, next to `app`. Record it on Linux; it needs no desktop, no Mac and no permission:

```bash
video/adapters/kinhin/record-app-flutter.sh              # writes video/raw/kinhin/app-flutter.mov and .json
video/scripts/make-reference.sh --adapter kinhin         # makes the small committed clip from it
video/scripts/build.sh --container --clip app=app-flutter   # the launch cut with it: video/out/launch-app-flutter/
```

It needs Flutter, Xvfb, xdotool, `dbus-run-session` and ffmpeg. It takes the same argument and environment variables as `record-app.sh`. The app runs in
an X server of its own with software rendering, in the light look and in English, 1000 x 785 at double size, with the pointer off the window.
There is no title bar in the picture, and none is drawn: the window shows only what the app draws (`"cover": false` in `adapter.json`
tells the laptop frame that there are no toolbar buttons to hide). The app asks for the fleet's state every 3 seconds, so two takes can
differ by a moment in when a step appears.

**At the cutover**, when the Flutter app is the product:

1. In `video/script/launch.json`, change `"clip": "app"` to `"clip": "app-flutter"`. Do the same in `examples/kinhin-30s.json` and in any other
   script with that clip and `"adapter": "kinhin"`. The targets have the same names, so a camera that uses them needs no change.
2. Check every claim of the script against what the new app and daemon really do (see [Keep it honest](#keep-it-honest)).
3. Record the clip again, build, and copy the result into `website/public/` as [The site](#the-site) says.
4. Remove the clip `app` with its recorders, once no script uses it.

Until then do not copy a build with `--clip` to the site.

## Build the launch video

```bash
video/scripts/build.sh --container                  # video/script/launch.json, in a container
video/scripts/build.sh --container --fast           # a preview
video/scripts/build.sh --container --quality high   # slower, larger encode
video/scripts/build.sh --project examples/kinhin-30s --container   # the 30-second cut
```

`launch` and `examples/kinhin-30s` use the `kinhin` adapter (`video/adapters/kinhin/adapter.json`), which sets two things
for every kinhin video: captions are **never burned into the picture**, in any format (the `.srt` is
still written, for a player), and the music is **The Arplands**. This is a rule for kinhin's own videos: do not set
`"captions": {"burn": true}` in a kinhin project, do not pass `--captions on` or `--captions all` when building one, and do not
publish a build made that way. Text that is part of a slide (a `caption` prop) is slide content, not a burned-in caption. A project can
still override the music (`"music": false`). How the build
works, and every setting, is in [Video config reference](video-config.md#build-flags).

`build.sh` is the developer path: it builds from this working tree, in a container (`--container`) or on this machine. What
users run is `kinhin video build`, which pulls a published image that has this `video/` folder inside it (`Dockerfile`'s
last layer) and runs `scripts/container-build.sh` against their repository. To try that flow against your working tree:

```bash
docker build -t kinhin-video:local video/        # or: container build -t kinhin-video:local "$PWD/video"
cd /path/to/some/repo && kinhin video build launch --image kinhin-video:local
```

Both runtimes build it. With Apple's `container` use an absolute build path that is not under a symlink (not `/tmp` or `/var/folders`,
which are symlinks on macOS): before `container` 1.5.0 (checked: 1.5.0 builds it correctly from a `/var/folders` path), `container build` silently copies no files from a directory when the context
path has a symlinked parent ([apple/container#2285](https://github.com/apple/container/issues/2285)), so `COPY . /work` yields an empty
suite. `scripts/build.sh --container` resolves the path for you. The image is published to `ghcr.io/rabinapps/kinhin-video` by `.github/workflows/video-image.yml`: every pull request that touches `video/` builds it and runs `video/scripts/image-smoke.sh` (a real video built and verified inside the image; publishes nothing), a push to `develop` and a weekly rebuild publish `:edge`, and a `v*` tag publishes `:<version>` (and `:latest` unless it is a prerelease). To run the same check yourself:

```bash
docker build -t kinhin-video:local video/ && video/scripts/image-smoke.sh kinhin-video:local
```

The kinhin launch video's music is [The Arplands](https://opengameart.org/content/the-arplands) by LordZintick (CC0: no
credit needed, anyone may reuse it), committed as `video/music/arplands-loop.mp3`: a 55-second loop at 120 bpm whose beat
starts at 0 s (its source and how it was derived are in `video/music/arplands-loop.json`). The other kinhin videos can use
the tracks baked into the image from `video/music/catalog.json`. Use only CC0 tracks in kinhin's own videos, and do not
commit tracks under licences that forbid redistributing the file on its own (Pixabay's does).

## Recording the app

kinhin's `record-app.sh` starts the demo at a known moment (`KINHIN_DEMO_ORIGIN`) and writes `app.json`; the `device` scene
starts the shot there. The recorder leaves the pointer out of the clip, so the mouse can move during a take. It also writes
`app-pointer.json` (where the pointer was and where it clicked), which a video's `autoZoom` follows: click where the camera should go
while the take runs, since a take with no clicks gives no zoom. After recording,
`scripts/make-reference.sh --adapter <name>` refreshes the adapter's `reference/` clips (`--terminal` for just the terminal
ones).

## How the build works

For the curious: these are the steps `kinhin video build` runs inside the image.

1. `scripts/voice.mjs` renders each cue of the narration.
2. `scripts/retime.mjs` makes each scene as long as its speech needs and writes `src/timing.ts`, `out/.work/timeline.json` and
   `out/.work/<slug>.captions.srt` (`out/.work/` is scratch; the container build removes it when it finishes).
3. `scripts/render-titles.mjs` renders every drawn scene headlessly (Playwright's Chromium) to `raw/scenes/<project>/`.
4. `scripts/frames.mjs` puts the device and terminal clips in their frames.
5. `scripts/fetch-music.mjs` finds the project's music track, checks its SHA-256 and writes `out/.work/music.json`. No track, no music.
6. `scripts/assemble.mjs` joins the scenes with short fades, the voice, music ducked under it, and captions into
   `out/<project>/<project>.mp4`, `.webm`, `-poster.png`, `-hero.gif` and `.srt`. Burned-in captions follow the project's
   `captions` block.

A scene is re-rendered only when something that shapes it changes, and so are its voice and its framed recording, so the cache at
`.kinhin/videos/.cache` makes a second build after a one-line edit fast (see [Faster rebuilds](videos-for-your-project.md#faster-rebuilds)).

Building the image on Apple's `container`: before 1.5.0, `container build` copies no files from a directory when the build path
passes through a symlink, such as `/tmp` or `/var/folders` ([apple/container#2285](https://github.com/apple/container/issues/2285)).
The suite is then empty (`Cannot find module '/work/scripts/...'`). Build from an absolute path that is not under a symlink, such as
your home folder, or upgrade `container`. Docker is not affected, and neither is the published image.

## Tests

```bash
video/scripts/test.sh                  # unit tests, seconds: themes, formats, projects, adapters, claims, CI planning, the verifier
video/scripts/test.sh --smoke          # + real builds in a container: hello, the template adapter, a bad claim, a bad theme
video/scripts/test.sh --standard       # + every theme, every format, every scene type, the cache, determinism
video/scripts/test.sh --full           # + the kinhin launch video in every CI look, and all the examples
```

The end-to-end tiers build real videos (in Apple's `container` or Docker; `--host` uses this machine) and judge them with
`video/scripts/verify.mjs`, the same checker CI uses: frame size, length, loudness, black frames, captions, poster and GIF,
and size budgets. [Marketing video in CI](ci-video.md) runs the suite's builds in GitHub Actions, opt-in.

## Updating Playwright

The image's base (`mcr.microsoft.com/playwright:vX.Y.Z-noble`, pinned by digest in `video/Dockerfile`) and `playwright-core` in
`video/package.json` must be the same version: Playwright refuses to launch with the browsers of another version. Dependabot cannot
change a Docker image and an npm package in one pull request, so it ignores both and you update them together:

1. Pick the new version and read its digest: `kinhin image digest mcr.microsoft.com/playwright:vX.Y.Z-noble` (the multi-arch index, so arm64
   and amd64 both resolve).
2. Change the `FROM` line in `video/Dockerfile` (tag and digest) and `playwright-core` in `video/package.json` (and `npm install` for the lockfile).
3. `docker build -t kinhin-video:local video/ && video/scripts/image-smoke.sh kinhin-video:local`, then `cd video && node --test tests/unit`.

The "Video image" workflow runs the same smoke test on a pull request, so a mismatch fails there.

## The site

**Rule: a video change ships with its site copy.** Any change to the launch video's script, adapter, clips or music, or to the
app UI it records, is not done until the rebuilt files are in `website/public/` in the same pull request.

Copy the built `<project>.mp4`, `<project>.webm` and `<project>-poster.png` from `video/out/<project>/` into `website/public/` as
`launch.mp4`, `launch.webm` and `launch-poster.png`. The home page shows the player only when `launch.mp4` exists, so
the site never renders a broken video. Keep the files small (under about 10 MB) or host them elsewhere. The player
can use `<project>.srt` for captions.

The home page shows the poster until someone presses play, so for the launch video use a frame with the app in it, not the
one the build picks. With jobs running and none failed, 19 seconds in for the current cut:

```bash
ffmpeg -y -ss 19 -i website/public/launch.mp4 -frames:v 1 -vf scale=1200:-2 website/public/launch-poster.png
```

## Keep it honest

Only claim what the repo supports. The numbers in [Benchmarks](benchmarks.md) come from one machine and are a sample;
say so. Forges and runtimes that are experimental or only planned (see [Forges](forges.md)) appear on screen only when labelled so: the kinhin adapter's
`claims.json` makes `scripts/video-claims-lint.mjs` fail a build that mentions them.

## Not yet covered

The demo fleet fills the Fleet screen and menu data. The other sidebar sections (Runtimes, Accounts, Toolchains,
Diagnostics, Settings) still show real (empty) data in demo mode; seeding them is the next step if a video needs to open
them.
