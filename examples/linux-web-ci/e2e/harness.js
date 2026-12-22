// The harness: everything one test run needs, started fresh and removed afterwards.
//
//   start()  initdb into a temp dir -> start Postgres on a free port -> load schema.sql -> start the app -> wait for /health
//   stop()   stop the app, stop Postgres, delete the temp dir
//
// Playwright calls start() from globalSetup and stop() from the teardown it returns (see global-setup.js). stop() also
// runs if start() fails half way, so a broken schema or a port clash never leaves a Postgres behind.
const { spawn, execFileSync } = require('node:child_process')
const fs = require('node:fs')
const net = require('node:net')
const os = require('node:os')
const path = require('node:path')
const { Client } = require('pg')

const root = path.join(__dirname, '..')

// A throwaway cluster has no use for the machine's locale, and a locale that is unset or invalid makes Postgres refuse
// to start on macOS ("postmaster became multithreaded"). The C locale works everywhere.
const pgEnv = { ...process.env, LC_ALL: 'C', LANG: 'C' }

// The Ubuntu package keeps its binaries out of PATH, under /usr/lib/postgresql/<major>/bin. Take the newest there,
// else whatever is on PATH (Homebrew's postgresql@NN, or a Postgres.app, on a Mac).
function findPostgresBin() {
  const base = '/usr/lib/postgresql'
  if (fs.existsSync(base)) {
    const majors = fs.readdirSync(base).filter((d) => /^\d+$/.test(d)).sort((a, b) => Number(b) - Number(a))
    for (const major of majors) {
      const dir = path.join(base, major, 'bin')
      if (fs.existsSync(path.join(dir, 'initdb'))) return dir
    }
  }
  for (const dir of (process.env.PATH || '').split(path.delimiter)) {
    if (dir && fs.existsSync(path.join(dir, 'initdb')) && fs.existsSync(path.join(dir, 'postgres'))) return dir
  }
  throw new Error(
    'PostgreSQL server binaries (initdb, postgres) not found under /usr/lib/postgresql/*/bin or on PATH. ' +
      'On a kinhin runner they come from the image: see provision-web-ci.sh.',
  )
}

// Ask the kernel for a free port. Another process could grab it before we use it; that is rare, and start() fails
// loudly with the server's own message when it happens.
function freePort() {
  return new Promise((resolve, reject) => {
    const srv = net.createServer()
    srv.once('error', reject)
    srv.listen(0, '127.0.0.1', () => {
      const { port } = srv.address()
      srv.close(() => resolve(port))
    })
  })
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms))

async function waitFor(what, check, timeoutMs, child) {
  const deadline = Date.now() + timeoutMs
  let lastError
  while (Date.now() < deadline) {
    if (child && child.exitCode !== null) throw new Error(`${what}: process exited with code ${child.exitCode}`)
    try {
      if (await check()) return
    } catch (err) {
      lastError = err
    }
    await sleep(100)
  }
  throw new Error(`${what} not ready after ${timeoutMs} ms${lastError ? `: ${lastError.message}` : ''}`)
}

function exited(child) {
  return child.exitCode !== null || child.signalCode !== null
}

async function stopChild(child, signal) {
  if (!child || exited(child)) return
  const done = new Promise((resolve) => child.once('exit', resolve))
  child.kill(signal)
  const timer = setTimeout(() => child.kill('SIGKILL'), 10_000)
  await done
  clearTimeout(timer)
}

async function start() {
  const state = { dir: null, postgres: null, app: null }
  const stop = async () => {
    // The app first (it holds database connections), then Postgres. SIGINT is Postgres's "fast shutdown".
    await stopChild(state.app, 'SIGTERM')
    await stopChild(state.postgres, 'SIGINT')
    if (state.dir) fs.rmSync(state.dir, { recursive: true, force: true })
  }

  try {
    const bin = findPostgresBin()
    state.dir = fs.mkdtempSync(path.join(os.tmpdir(), 'e2e-'))
    const data = path.join(state.dir, 'data')
    const sockets = path.join(state.dir, 'sock')
    fs.mkdirSync(sockets)

    // A cluster of its own, in a directory of its own, owned by whoever runs the tests. No sudo, no system service.
    execFileSync(path.join(bin, 'initdb'), ['-D', data, '-U', 'postgres', '-A', 'trust', '--no-sync', '-E', 'UTF8', '--locale=C'], {
      stdio: 'pipe',
      env: pgEnv,
    })

    const dbPort = await freePort()
    // fsync off: the data is thrown away, so durability is wasted time. TCP on loopback only, sockets inside the temp dir.
    state.postgres = spawn(
      path.join(bin, 'postgres'),
      ['-D', data, '-p', String(dbPort), '-k', sockets, '-c', 'listen_addresses=127.0.0.1', '-c', 'fsync=off'],
      { stdio: ['ignore', 'inherit', 'inherit'], env: pgEnv },
    )
    const databaseUrl = `postgresql://postgres@127.0.0.1:${dbPort}/postgres`

    await waitFor(
      'postgres',
      async () => {
        const c = new Client({ connectionString: databaseUrl })
        await c.connect()
        await c.end()
        return true
      },
      30_000,
      state.postgres,
    )

    const c = new Client({ connectionString: databaseUrl })
    await c.connect()
    await c.query(fs.readFileSync(path.join(root, 'schema.sql'), 'utf8'))
    await c.end()

    const appPort = await freePort()
    state.app = spawn(process.execPath, [path.join(root, 'server.js')], {
      cwd: root,
      env: { ...process.env, DATABASE_URL: databaseUrl, PORT: String(appPort) },
      stdio: ['ignore', 'inherit', 'inherit'],
    })
    const baseURL = `http://127.0.0.1:${appPort}`
    await waitFor('app /health', async () => (await fetch(`${baseURL}/health`)).ok, 30_000, state.app)

    return { baseURL, databaseUrl, stop }
  } catch (err) {
    await stop() // half-started is still cleaned up
    throw err
  }
}

module.exports = { start }
