// Starts a command as `srt --settings FILE -c COMMAND` does (its arguments, after the path of `srt`), with a rule of kinhin
// added to the Seatbelt profile. `SrtLauncher+Seatbelt.swift`.
//
// `srt` allows POSIX shared memory and has no setting for it. A segment is no file, outlives its run and cannot be listed on
// macOS, so one run could leave a message for a later one. A later rule wins over an earlier one.
//
// It follows `dist/cli.js` of the pinned `srt`, which offers no way to add a rule: the profile reaches `sandbox-exec` as one
// quoted word of a shell command, and a small shell in its place joins the rule to it. Nothing runs when that word is not
// where it is expected.
import { spawn } from 'node:child_process'
import { readFileSync, realpathSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { pathToFileURL } from 'node:url'

const rules = '(deny ipc-posix-shm*)'
const [srt, , settings, , command] = process.argv.slice(2)
const refuse = message => {
  console.error(`kinhin: ${message}; nothing was run`)
  process.exit(97)
}
const quote = text => "'" + text.replace(/'/g, `'"'"'`) + "'"

try {
  const library = join(dirname(realpathSync(srt)), 'index.js')
  const { SandboxManager, SandboxRuntimeConfigSchema } = await import(pathToFileURL(library).href)
  const config = SandboxRuntimeConfigSchema.safeParse(JSON.parse(readFileSync(settings, 'utf8')))
  if (!config.success) refuse(`${settings} does not hold a valid config`)

  // Until there is a child to pass an interrupt on to, it stops the run.
  const interrupted = new AbortController()
  const interrupt = signal => interrupted.abort(new Error(`interrupted by ${signal}`))
  process.once('SIGINT', interrupt)
  process.once('SIGTERM', interrupt)
  try {
    await SandboxManager.initialize(config.data)
  } catch (error) {
    interrupted.signal.throwIfAborted()
    throw error
  }
  const wrapped = await SandboxManager.wrapWithSandbox(command, undefined, undefined, interrupted.signal)

  const start = ' /usr/bin/sandbox-exec -p '
  const at = wrapped.indexOf(start + "'(version 1)")
  if (at < 0) refuse('srt made no Seatbelt profile that kinhin can add its rules to')
  const join2 = 'rules=$1; profile=$2; shift 2; exec /usr/bin/sandbox-exec -p "$profile\n$rules" "$@"'
  const extended =
    wrapped.slice(0, at) + ` /bin/sh -c ${quote(join2)} sh ${quote(rules)} ` + wrapped.slice(at + start.length)

  interrupted.signal.throwIfAborted()
  process.off('SIGINT', interrupt)
  process.off('SIGTERM', interrupt)
  const child = spawn(extended, { shell: true, stdio: 'inherit' })
  child.on('exit', (code, signal) => {
    SandboxManager.cleanupAfterCommand()
    if (signal === 'SIGINT' || signal === 'SIGTERM') process.exit(0)
    if (signal) {
      console.error(`Process killed by signal: ${signal}`)
      process.exit(1)
    }
    process.exit(code ?? 0)
  })
  child.on('error', error => {
    console.error(`Failed to execute command: ${error.message}`)
    process.exit(1)
  })
  process.on('SIGINT', () => child.kill('SIGINT'))
  process.on('SIGTERM', () => child.kill('SIGTERM'))
} catch (error) {
  console.error(`Error: ${error instanceof Error ? error.message : String(error)}`)
  process.exit(1)
}
