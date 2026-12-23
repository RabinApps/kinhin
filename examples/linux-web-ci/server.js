// A tiny notes app: list and add notes, stored in PostgreSQL. No framework, so the harness is the interesting part.
const http = require('node:http')
const fs = require('node:fs')
const path = require('node:path')
const { Pool } = require('pg')

const pool = new Pool({ connectionString: process.env.DATABASE_URL })
const page = fs.readFileSync(path.join(__dirname, 'public', 'index.html'))

function readBody(req) {
  return new Promise((resolve, reject) => {
    let data = ''
    req.on('data', (chunk) => (data += chunk))
    req.on('end', () => resolve(data))
    req.on('error', reject)
  })
}

const server = http.createServer(async (req, res) => {
  try {
    if (req.method === 'GET' && req.url === '/') {
      res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' }).end(page)
    } else if (req.method === 'GET' && req.url === '/health') {
      await pool.query('SELECT 1') // healthy means the database answers, not just that the port is open
      res.writeHead(200, { 'content-type': 'text/plain' }).end('ok')
    } else if (req.method === 'GET' && req.url === '/api/notes') {
      const { rows } = await pool.query('SELECT id, body FROM notes ORDER BY id')
      res.writeHead(200, { 'content-type': 'application/json' }).end(JSON.stringify(rows))
    } else if (req.method === 'POST' && req.url === '/api/notes') {
      const { body } = JSON.parse(await readBody(req))
      if (typeof body !== 'string' || body.trim() === '') {
        res.writeHead(400, { 'content-type': 'application/json' }).end('{"error":"body is required"}')
        return
      }
      const { rows } = await pool.query('INSERT INTO notes (body) VALUES ($1) RETURNING id, body', [body.trim()])
      res.writeHead(201, { 'content-type': 'application/json' }).end(JSON.stringify(rows[0]))
    } else {
      res.writeHead(404).end('not found')
    }
  } catch (err) {
    console.error(err)
    res.writeHead(500).end('server error')
  }
})

const port = Number(process.env.PORT || 3000)
server.listen(port, '127.0.0.1', () => console.log(`notes app on http://127.0.0.1:${port}`))

// Close cleanly so the harness's SIGTERM never leaves a connection open against Postgres.
for (const signal of ['SIGTERM', 'SIGINT']) {
  process.on(signal, () => server.close(() => pool.end().then(() => process.exit(0))))
}
