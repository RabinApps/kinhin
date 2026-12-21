const { start } = require('./harness')

// Playwright runs this once before the tests. Whatever it returns is run once after them, pass or fail.
module.exports = async () => {
  const env = await start()
  // Workers are started after this and inherit process.env, which is how the tests find the app and the database.
  process.env.BASE_URL = env.baseURL
  process.env.DATABASE_URL = env.databaseUrl

  // Ctrl-C and a cancelled CI job send a signal to this process; stop what we started before dying.
  for (const signal of ['SIGINT', 'SIGTERM']) {
    process.once(signal, () => env.stop().finally(() => process.exit(130)))
  }
  return env.stop
}
