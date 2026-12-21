const { defineConfig, devices } = require('@playwright/test')

module.exports = defineConfig({
  testDir: './e2e',
  testMatch: '*.spec.js',
  globalSetup: require.resolve('./e2e/global-setup.js'),
  // One database shared by every test, so one test at a time. Give each worker its own database to go parallel.
  workers: 1,
  fullyParallel: false,
  retries: process.env.CI ? 1 : 0,
  reporter: process.env.CI ? [['list'], ['html', { open: 'never' }]] : 'list',
  use: {
    // Keep the trace of any test that fails, and of its retry: the first thing to open when a CI run goes red.
    trace: 'retain-on-failure',
  },
  projects: [{ name: 'chromium', use: { ...devices['Desktop Chrome'] } }],
})
