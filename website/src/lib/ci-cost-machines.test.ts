import assert from 'node:assert/strict'
import { test } from 'node:test'
import { SETTINGS } from './ci-cost.ts'
import { hostOsPatch, hostPresetPatch, initialForm, scenarioFromForm, setupForJobOs, setupInputFromForm, setupPresetPatch } from './ci-cost-form.ts'
import {
  DEFAULT_SETUP_PRESET,
  defaultRunnerRow,
  financeMonthly,
  financeMonths,
  fitSetup,
  HOST_PRESETS,
  hostPreset,
  MACHINE_SETTINGS,
  machinePlan,
  RUNTIME_ORDER,
  SETUP_PRESETS,
  type FitInput,
  type RunnerRow,
} from './ci-cost-machines.ts'

const close = (actual: number, expected: number, eps = 1e-9) =>
  assert.ok(Math.abs(actual - expected) <= eps, `${actual} is not within ${eps} of ${expected}`)

const RESERVE = { cpu: 2, ramGb: 4 }
const HOST_18_64 = { os: 'macos' as const, cpu: 18, ramGb: 64 }

function rows(active: RunnerRow[]): RunnerRow[] {
  return RUNTIME_ORDER.map((runtime) => ({
    ...defaultRunnerRow(runtime),
    ...(active.find((row) => row.runtime === runtime) ?? {}),
  }))
}

// MARK: - Capacity

test('18-core / 64 GB example: 19 vCPU does not fit and the 16 vCPU version does', () => {
  const failing = fitSetup({
    host: HOST_18_64,
    reserve: RESERVE,
    rows: rows([
      { runtime: 'tart-macos', count: 2, vcpu: 6, ramGb: 16, runnersPerVm: 1 },
      { runtime: 'appleContainer', count: 1, vcpu: 6, ramGb: 16 },
      { runtime: 'docker', count: 1, vcpu: 1, ramGb: 2 },
    ]),
  })
  assert.equal(failing.usableCpu, 16)
  assert.equal(failing.usableRamGb, 60)
  assert.equal(failing.usedCpu, 19)
  assert.equal(failing.usedRamGb, 50)
  assert.equal(failing.overCpu, 3)
  assert.equal(failing.overRamGb, 0)
  assert.equal(failing.fits, false)
  assert.equal(failing.valid, false)
  assert.equal(failing.macosVms, 2)
  assert.equal(failing.dockerSlots, 1)
  assert.deepEqual(failing.runners, { macos: 2, linux: 2, windows: 0 })
  assert.equal(failing.room['tart-macos'], 0)

  const fitting = fitSetup({
    host: HOST_18_64,
    reserve: RESERVE,
    rows: rows([
      { runtime: 'tart-macos', count: 2, vcpu: 6, ramGb: 16, runnersPerVm: 1 },
      { runtime: 'appleContainer', count: 1, vcpu: 3, ramGb: 16 },
      { runtime: 'docker', count: 1, vcpu: 1, ramGb: 2 },
    ]),
  })
  assert.equal(fitting.usedCpu, 16)
  assert.equal(fitting.usedRamGb, 50)
  assert.equal(fitting.overCpu, 0)
  assert.equal(fitting.overRamGb, 0)
  assert.equal(fitting.fits, true)
  assert.equal(fitting.valid, true)
  assert.deepEqual(fitting.runners, { macos: 2, linux: 2, windows: 0 })
})

test('the host reserve comes off CPU and RAM before any runner row is counted', () => {
  const base: FitInput = {
    host: { os: 'macos', cpu: 12, ramGb: 16 },
    reserve: RESERVE,
    rows: rows([{ runtime: 'appleContainer', count: 3, vcpu: 2, ramGb: 4 }]),
  }
  const fit = fitSetup(base)
  assert.equal(fit.usableCpu, 10)
  assert.equal(fit.usableRamGb, 12)
  assert.equal(fit.usedCpu, 6)
  assert.equal(fit.usedRamGb, 12)
  assert.equal(fit.valid, true)
  assert.equal(fit.runners.linux, 3)

  const over = fitSetup({ ...base, rows: rows([{ runtime: 'appleContainer', count: 4, vcpu: 2, ramGb: 4 }]) })
  assert.equal(over.overCpu, 0)
  assert.equal(over.overRamGb, 4)
  assert.equal(over.fits, false)
  assert.equal(over.valid, false)

  const noReserve = fitSetup({
    host: { os: 'macos', cpu: 12, ramGb: 16 },
    reserve: { cpu: 0, ramGb: 0 },
    rows: rows([{ runtime: 'appleContainer', count: 4, vcpu: 2, ramGb: 4 }]),
  })
  assert.equal(noReserve.usableRamGb, 16)
  assert.equal(noReserve.valid, true)

  const largeReserve = fitSetup({ host: { os: 'macos', cpu: 2, ramGb: 4 }, reserve: { cpu: 4, ramGb: 8 }, rows: rows([]) })
  assert.equal(largeReserve.usableCpu, 0)
  assert.equal(largeReserve.usableRamGb, 0)
  assert.equal(largeReserve.valid, true)
})

test('the maximum fit helper counts CPU, RAM and per-runtime caps', () => {
  const roomy = fitSetup({
    host: { os: 'macos', cpu: 12, ramGb: 32 },
    reserve: RESERVE,
    rows: rows([{ runtime: 'appleContainer', count: 1, vcpu: 2, ramGb: 4 }]),
  })
  // Usable 10 vCPU / 28 GB; one row uses 2 / 4, leaving 8 / 24: 4 more at 2 vCPU / 4 GB.
  assert.equal(roomy.room.appleContainer, 4)

  const macRoom = fitSetup({
    host: HOST_18_64,
    reserve: RESERVE,
    rows: rows([{ runtime: 'tart-macos', count: 1, vcpu: 6, ramGb: 16, runnersPerVm: 2 }]),
  })
  assert.equal(macRoom.room['tart-macos'], 1)

  const dockerRoom = fitSetup({
    host: HOST_18_64,
    reserve: RESERVE,
    rows: rows([{ runtime: 'docker', count: 0, vcpu: 1, ramGb: 2 }]),
  })
  assert.equal(dockerRoom.room.docker, 8)
})

// MARK: - Runtime limits

test('macOS Tart VMs stop at two per Mac and runners per VM multiplies runners', () => {
  const two = fitSetup({
    host: HOST_18_64,
    reserve: RESERVE,
    rows: rows([{ runtime: 'tart-macos', count: 2, vcpu: 6, ramGb: 16, runnersPerVm: 2 }]),
  })
  assert.equal(two.macosVms, 2)
  assert.equal(two.runners.macos, 4)
  assert.equal(two.usedCpu, 12)
  assert.equal(two.valid, true)
  assert.equal(two.room['tart-macos'], 0)

  const three = fitSetup({
    host: HOST_18_64,
    reserve: RESERVE,
    rows: rows([{ runtime: 'tart-macos', count: 3, vcpu: 4, ramGb: 8 }]),
  })
  assert.equal(three.macosVms, 3)
  assert.equal(three.fits, true)
  assert.equal(three.valid, false)
  assert.equal(three.room['tart-macos'], 0)

  const capped = fitSetup({
    host: HOST_18_64,
    reserve: RESERVE,
    rows: rows([{ runtime: 'tart-macos', count: 1, vcpu: 4, ramGb: 8, runnersPerVm: 12 }]),
  })
  assert.equal(capped.runners.macos, 8)
})

test('Docker stops at eight slots per machine and Linux hosts run Docker only', () => {
  const eight = fitSetup({
    host: HOST_18_64,
    reserve: RESERVE,
    rows: rows([{ runtime: 'docker', count: 8, vcpu: 1, ramGb: 2 }]),
  })
  assert.equal(eight.dockerSlots, 8)
  assert.equal(eight.valid, true)
  assert.equal(eight.runners.linux, 8)
  assert.equal(eight.room.docker, 0)

  const nine = fitSetup({
    host: HOST_18_64,
    reserve: RESERVE,
    rows: rows([{ runtime: 'docker', count: 9, vcpu: 1, ramGb: 2 }]),
  })
  assert.equal(nine.dockerSlots, 9)
  assert.equal(nine.fits, true)
  assert.equal(nine.valid, false)
  assert.equal(nine.room.docker, 0)

  const linux = { os: 'linux' as const, cpu: 12, ramGb: 32 }
  const dockerOnly = fitSetup({
    host: linux,
    reserve: RESERVE,
    rows: rows([{ runtime: 'docker', count: 5, vcpu: 2, ramGb: 4 }]),
  })
  assert.equal(dockerOnly.valid, true)
  assert.equal(dockerOnly.runners.linux, 5)
  assert.equal(dockerOnly.runners.macos, 0)

  const mixedOnLinux = fitSetup({
    host: linux,
    reserve: RESERVE,
    rows: rows([
      { runtime: 'docker', count: 1, vcpu: 2, ramGb: 4 },
      { runtime: 'tart-macos', count: 1, vcpu: 4, ramGb: 8 },
      { runtime: 'appleContainer', count: 1, vcpu: 2, ramGb: 4 },
    ]),
  })
  assert.deepEqual(mixedOnLinux.incompatible, ['tart-macos', 'appleContainer'])
  assert.equal(mixedOnLinux.valid, false)
  assert.equal(mixedOnLinux.runners.macos, 0)
  assert.equal(mixedOnLinux.runners.linux, 1)
  assert.equal(mixedOnLinux.room['tart-macos'], 0)
  assert.equal(mixedOnLinux.room.appleContainer, 0)
})

test('runner shapes keep Kinhin minimums and clamp runners per VM', () => {
  const fit = fitSetup({
    host: HOST_18_64,
    reserve: RESERVE,
    rows: rows([
      { runtime: 'tart-macos', count: 1, vcpu: 0, ramGb: 0, runnersPerVm: 12 },
      { runtime: 'appleContainer', count: 1, vcpu: 0, ramGb: 1 },
      { runtime: 'docker', count: 1, vcpu: 0, ramGb: 0 },
    ]),
  })
  // Minimums: VM/Apple container 1 vCPU / 2 GB, Docker 1 vCPU / 1 GB.
  assert.equal(fit.usedCpu, 3)
  assert.equal(fit.usedRamGb, 5)
  assert.equal(fit.runners.macos, 8)
  assert.equal(fit.runners.linux, 2)
  assert.equal(fit.valid, true)
})

// MARK: - Machine prices and plans

test('host prices match the checked Apple and Linux example prices', () => {
  const expected: Record<string, number> = {
    macMiniM6Base: 899,
    macMiniM6_32: 1799,
    macMiniM5Pro15: 1699,
    macMiniM5Pro18_24: 1899,
    macMiniM5Pro18_64_512: 2899,
    macMiniM5Pro18_64_1TB: 3199,
    linuxMs01: 775,
    linuxK8Plus: 920,
    linuxUm890: 1575,
  }
  assert.equal(HOST_PRESETS.length, Object.keys(expected).length)
  for (const preset of HOST_PRESETS) {
    assert.equal(preset.upfront, expected[preset.id], preset.id)
    assert.ok(preset.source in MACHINE_SETTINGS.sources, preset.id)
  }
  assert.equal(MACHINE_SETTINGS.hostPricesChecked, '2026-12-22')
  assert.equal(hostPreset('macMiniM6Base').cpu, 12)
  assert.equal(hostPreset('macMiniM6Base').ramGb, 16)
  assert.equal(hostPreset('macMiniM5Pro18_64_512').cpu, 18)
  assert.equal(hostPreset('macMiniM5Pro18_64_512').ramGb, 64)
  close(financeMonthly(899, 12), 899 / 12)
  close(financeMonthly(899, 0), 899)
  assert.equal(financeMonths(0), 1)
})

test('machine plan counts whole machines and marks unavailable cases', () => {
  const fit = fitSetup({
    host: HOST_18_64,
    reserve: RESERVE,
    rows: rows([{ runtime: 'appleContainer', count: 2, vcpu: 2, ramGb: 4 }]),
  })
  const plan = machinePlan({ os: 'linux', neededRunners: 5, bestHosted: 500, hostMonthly: 75, fit })
  assert.equal(plan.available, true)
  assert.equal(plan.runnersPerMachine, 2)
  assert.equal(plan.machines, 3)
  assert.equal(plan.monthly, 225)
  assert.equal(plan.savings, 275)
  assert.equal(machinePlan({ os: 'linux', neededRunners: 4, bestHosted: 500, hostMonthly: 75, fit }).machines, 2)
  assert.equal(machinePlan({ os: 'linux', neededRunners: 0, bestHosted: 500, hostMonthly: 75, fit }).machines, 0)

  const windows = machinePlan({ os: 'windows', neededRunners: 5, bestHosted: 500, hostMonthly: 75, fit })
  assert.equal(windows.available, false)
  assert.equal(windows.reason, 'windows')
  assert.equal(windows.runnersPerMachine, 0)

  const noRunners = machinePlan({ os: 'macos', neededRunners: 5, bestHosted: 500, hostMonthly: 75, fit })
  assert.equal(noRunners.available, false)
  assert.equal(noRunners.reason, 'no-runners')

  const invalid = machinePlan({ os: 'linux', neededRunners: null, bestHosted: 500, hostMonthly: 75, fit })
  assert.equal(invalid.available, false)
  assert.equal(invalid.reason, 'invalid')

  const over = fitSetup({
    host: HOST_18_64,
    reserve: RESERVE,
    rows: rows([{ runtime: 'docker', count: 20, vcpu: 2, ramGb: 4 }]),
  })
  const notFit = machinePlan({ os: 'linux', neededRunners: 5, bestHosted: 500, hostMonthly: 75, fit: over })
  assert.equal(notFit.available, false)
  assert.equal(notFit.reason, 'not-fit')
})

test('hosted can be cheaper than own machines', () => {
  const form = initialForm()
  const result = scenarioFromForm({ ...form, minutesText: '1,000', upfront: '160' })
  close(result.bestHosted, 8)
  assert.equal(result.plan.available, true)
  assert.equal(result.plan.machines, 1)
  close(result.plan.monthly, 160 / 12)
  assert.ok(result.plan.savings < 0)
})

// MARK: - Setup presets and form

test('setup presets fit with the default reserve and show their runner counts', () => {
  const expected = {
    linuxContainers: { usedCpu: 6, usedRamGb: 12, linux: 3, macos: 0 },
    macosOnly: { usedCpu: 12, usedRamGb: 32, linux: 0, macos: 4 },
    mixed: { usedCpu: 8, usedRamGb: 20, linux: 2, macos: 2 },
    mixed18: { usedCpu: 16, usedRamGb: 50, linux: 2, macos: 2 },
  }
  for (const preset of SETUP_PRESETS) {
    const form = { ...initialForm(), ...setupPresetPatch(preset.id, 'linux') }
    const fit = fitSetup(setupInputFromForm(form))
    const want = expected[preset.id]
    assert.equal(fit.valid, true, preset.id)
    assert.equal(fit.usedCpu, want.usedCpu, preset.id)
    assert.equal(fit.usedRamGb, want.usedRamGb, preset.id)
    assert.equal(fit.runners.linux, want.linux, preset.id)
    assert.equal(fit.runners.macos, want.macos, preset.id)
  }
  assert.equal(DEFAULT_SETUP_PRESET, 'linuxContainers')
})

test('switching job OS picks a matching setup preset when the current setup has no runners for it', () => {
  const form = initialForm()
  assert.deepEqual(setupForJobOs('windows', form), {})

  const mac = { ...form, ...setupForJobOs('macos', form) }
  assert.equal(mac.os, 'macos')
  assert.equal(mac.runner, SETTINGS.osRunners.macos)
  assert.equal(mac.setupPreset, 'macosOnly')
  assert.equal(mac.hostPreset, 'macMiniM5Pro18_64_1TB')
  assert.equal(scenarioFromForm(mac).plan.available, true)

  const back = { ...mac, ...setupForJobOs('linux', mac) }
  assert.equal(back.os, 'linux')
  assert.equal(back.setupPreset, 'linuxContainers')
  assert.equal(back.hostPreset, 'macMiniM6Base')
  assert.equal(scenarioFromForm(back).plan.available, true)

  // A custom setup that already has the requested OS runners stays as it is.
  const custom = {
    ...form,
    setupPreset: 'custom' as const,
    runners: { ...form.runners, 'tart-macos': { ...form.runners['tart-macos'], count: '1' } },
  }
  assert.deepEqual(setupForJobOs('macos', custom), {})
})

test('default form uses the M6 16 GB Mac mini, three Apple containers and $899 over 12 months', () => {
  const form = initialForm()
  assert.equal(form.hostPreset, 'macMiniM6Base')
  assert.equal(form.setupPreset, 'linuxContainers')
  assert.equal(form.hostOs, 'macos')
  assert.equal(form.hostCpu, '12')
  assert.equal(form.hostRamGb, '16')
  assert.equal(form.hostStorageGb, '256')
  assert.equal(form.upfront, '899')
  assert.equal(form.financeMonths, '12')
  assert.equal(form.reserveCpu, '2')
  assert.equal(form.reserveRamGb, '4')
  assert.equal(form.runners.appleContainer.count, '3')
  assert.equal(form.runners.appleContainer.vcpu, '2')
  assert.equal(form.runners.appleContainer.ramGb, '4')

  const result = scenarioFromForm(form)
  assert.equal(result.fit.valid, true)
  assert.equal(result.plan.available, true)
  assert.equal(result.plan.runnersPerMachine, 3)
  assert.equal(result.plan.machines, 1)
  close(result.hostMonthly, 899 / 12)
  close(result.plan.monthly, 899 / 12)
  close(result.plan.savings, 80 - 899 / 12)
  assert.ok(result.sizing)
  assert.equal(result.sizing.runners, 3)
})

test('host and setup preset patches update the form and reset to custom', () => {
  const form = initialForm()
  const linux = { ...form, ...hostPresetPatch('linuxMs01', form) }
  assert.equal(linux.hostPreset, 'linuxMs01')
  assert.equal(linux.setupPreset, 'custom')
  assert.equal(linux.hostOs, 'linux')
  assert.equal(linux.upfront, '775')

  const custom = { ...form, ...hostPresetPatch('custom') }
  assert.equal(custom.hostPreset, 'custom')
  assert.equal(custom.hostCpu, form.hostCpu)

  const mac = { ...form, ...setupPresetPatch('macosOnly', 'linux') }
  assert.equal(mac.os, 'macos')
  assert.equal(mac.runner, SETTINGS.osRunners.macos)
  assert.equal(setupPresetPatch('mixed', 'macos').os, 'macos')
  assert.equal(setupPresetPatch('mixed', 'windows').os, 'linux')
})

test('setup presets reset the host reserve so their capacity claims always hold', () => {
  const changed = { ...initialForm(), reserveCpu: '8', reserveRamGb: '24', financeMonths: '3' }
  const form = { ...changed, ...setupPresetPatch('mixed18', changed.os) }
  assert.equal(form.reserveCpu, '2')
  assert.equal(form.reserveRamGb, '4')
  assert.equal(form.financeMonths, '3')
  const result = scenarioFromForm(form)
  assert.equal(result.fit.valid, true)
  assert.equal(result.fit.usedCpu, 16)
  assert.equal(result.fit.usedRamGb, 50)
})

test('choosing a Linux host moves active Apple containers to Docker slots', () => {
  const form = initialForm()
  for (const [patch, upfront] of [[hostPresetPatch('linuxMs01', form), 775], [hostOsPatch('linux', form), 899]] as const) {
    const linux = { ...form, ...patch }
    assert.equal(linux.hostOs, 'linux')
    assert.equal(linux.runners.appleContainer.count, '0')
    assert.equal(linux.runners.docker.count, '3')
    assert.equal(linux.runners.docker.vcpu, '2')
    assert.equal(linux.runners.docker.ramGb, '4')
    const result = scenarioFromForm(linux)
    assert.equal(result.fit.valid, true)
    assert.equal(result.fit.incompatible.length, 0)
    assert.equal(result.fit.runners.linux, 3)
    assert.equal(result.plan.available, true)
    assert.equal(result.plan.runnersPerMachine, 3)
    assert.equal(result.plan.machines, 1)
    close(result.plan.monthly, upfront / 12)
  }

  // Existing Docker rows stay untouched so a mixed shape is not silently merged.
  const withDocker = {
    ...form,
    runners: { ...form.runners, docker: { ...form.runners.docker, count: '1' } },
  }
  const kept = { ...form, ...hostPresetPatch('linuxMs01', withDocker) }
  assert.equal(kept.runners.appleContainer.count, '3')
  assert.equal(kept.runners.docker.count, '1')
  assert.equal(scenarioFromForm(kept).fit.valid, false)
})

test('a Linux host still marks Tart and Apple runner rows incompatible', () => {
  let form = { ...initialForm(), ...hostPresetPatch('linuxMs01', initialForm()) }
  form = {
    ...form,
    runners: {
      ...form.runners,
      'tart-macos': { ...form.runners['tart-macos'], count: '1', vcpu: '4', ramGb: '8' },
      docker: { ...form.runners.docker, count: '5' },
    },
  }
  const result = scenarioFromForm(form)
  assert.equal(result.fit.valid, false)
  assert.deepEqual(result.fit.incompatible, ['tart-macos'])
  assert.equal(result.plan.reason, 'not-fit')
  assert.equal(result.fit.runners.macos, 0)
  assert.equal(result.fit.runners.linux, 5)
})

test('Windows jobs have no self-hosted plan', () => {
  const result = scenarioFromForm({ ...initialForm(), os: 'windows', runner: SETTINGS.osRunners.windows })
  assert.equal(result.plan.available, false)
  assert.equal(result.plan.reason, 'windows')
  assert.equal(result.plan.runnersPerMachine, 0)
})
