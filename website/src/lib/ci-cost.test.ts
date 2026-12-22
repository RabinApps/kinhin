import assert from 'node:assert/strict'
import { test } from 'node:test'
import { initialForm, scenarioFromForm } from './ci-cost-form.ts'
import {
  erlangB,
  erlangC,
  meanWait,
  minutesToSlider,
  peakArrivalsPerMinute,
  presetScenario,
  scenario,
  selfHostedCost,
  SETTINGS,
  sizeRunners,
  sliderToMinutes,
  type ScenarioInput,
} from './ci-cost.ts'

const close = (actual: number, expected: number, eps = 1e-9) =>
  assert.ok(Math.abs(actual - expected) <= eps, `${actual} is not within ${eps} of ${expected}`)

const base: ScenarioInput = {
  minutes: 10000,
  runner: 'linux-4',
  duration: 5,
  busyDays: 22,
  busyHours: 10,
  busyShare: 0.8,
  peakFactor: 1.5,
  maxWaitProb: 0.1,
  maxMeanWait: 1,
  machineMonthly: 75,
  runnersPerMachine: 3,
}

// MARK: - Hosted cost

test('hosted cost is minutes times the runner list price', () => {
  close(scenario({ ...base, minutes: 1000, runner: 'linux-4' }).hosted, 12)
  close(scenario({ ...base, minutes: 1000, runner: 'windows-4' }).hosted, 22)
  close(scenario({ ...base, minutes: 1000, runner: 'macos' }).hosted, 62)
  close(scenario({ ...base, minutes: 1000, runner: 'macos-m2pro' }).hosted, 102)
})

test('blacksmith cost is minutes times its list price for the closest runner', () => {
  const blacksmith = (runner: string, minutes = 1000) => scenario({ ...base, minutes, runner }).blacksmith
  close(blacksmith('linux-2'), 4)
  close(blacksmith('linux-4'), 8)
  close(blacksmith('linux-8'), 16)
  close(blacksmith('linux-16'), 32)
  close(blacksmith('windows-2'), 8)
  close(blacksmith('windows-4'), 16)
  close(blacksmith('windows-8'), 32)
  close(blacksmith('macos'), 80)
  close(blacksmith('macos-12'), 160)
  close(blacksmith('macos-m2pro'), 80)
})

test('savings compare own machines with the cheaper hosted option', () => {
  const linux = scenario({ ...base })
  close(linux.hosted, 120)
  close(linux.blacksmith, 80)
  close(linux.bestHosted, 80)
  assert.equal(linux.selfHosted, 75)
  assert.equal(linux.savings, 5)

  const mac = scenario({ ...base, runner: 'macos' })
  close(mac.hosted, 620)
  close(mac.blacksmith, 800)
  close(mac.bestHosted, 620)
  assert.equal(mac.savings, 545)
})

// MARK: - Peak arrivals

test('peak arrival rate uses the busy share and peak factor', () => {
  const full = peakArrivalsPerMinute({ jobsPerMonth: 600, busyDays: 22, busyHours: 10, busyShare: 1, peakFactor: 2 })
  close(full, 1200 / (220 * 60))
  const none = peakArrivalsPerMinute({ jobsPerMonth: 600, busyDays: 22, busyHours: 10, busyShare: 0, peakFactor: 2 })
  close(none, 600 / (510 * 60))
})

test('peak arrival rate caps busy hours at 730 and forces share to 1 when no hours remain', () => {
  // 31 days × 24 hours = 744 busy hours, capped at 730. With no off hours, share is 1 even at 0%.
  close(peakArrivalsPerMinute({ jobsPerMonth: 730, busyDays: 31, busyHours: 24, busyShare: 0, peakFactor: 1 }), 1 / 60)
  close(peakArrivalsPerMinute({ jobsPerMonth: 730, busyDays: 31, busyHours: 24, busyShare: 1, peakFactor: 1 }), 1 / 60)
})

test('peak arrival rate is zero without jobs or busy hours', () => {
  assert.equal(peakArrivalsPerMinute({ jobsPerMonth: 0, busyDays: 22, busyHours: 10, busyShare: 1, peakFactor: 2 }), 0)
  assert.equal(peakArrivalsPerMinute({ jobsPerMonth: 100, busyDays: 0, busyHours: 10, busyShare: 1, peakFactor: 2 }), 0)
})

// MARK: - Erlang C

test('Erlang B and C return zero for no load', () => {
  assert.equal(erlangB(4, 0), 0)
  assert.equal(erlangC(4, 0), 0)
  assert.equal(meanWait(4, 0, 5), 0)
  assert.equal(erlangB(0, 2), 1)
})

test('Erlang C is 1 and mean wait is infinite when n <= a', () => {
  assert.equal(erlangC(4, 4), 1)
  assert.equal(erlangC(3, 4), 1)
  assert.equal(meanWait(4, 4, 5), Infinity)
  assert.equal(meanWait(3, 4, 5), Infinity)
})

test('Erlang B and C match the recursion for a simple case', () => {
  close(erlangB(2, 1), 0.2)
  close(erlangC(2, 1), 1 / 3)
  close(meanWait(2, 1, 3), 1)
})

// MARK: - Runner sizing

test('runner sizing meets both queue targets and is minimal', () => {
  const sizing = sizeRunners({ arrivalsPerMinute: 0.1, durationMinutes: 5, maxWaitProb: 0.1, maxMeanWait: 1 })
  assert.ok(sizing)
  assert.ok(sizing.runners >= 1)
  assert.ok(sizing.waitProb <= 0.1 + SETTINGS.tolerance)
  assert.ok(sizing.meanWait <= 1 + SETTINGS.tolerance)
  close(sizing.utilisation, 0.5 / sizing.runners)
  const fewer = sizing.runners - 1
  const fewerFails = erlangC(fewer, 0.5) > 0.1 + SETTINGS.tolerance || meanWait(fewer, 0.5, 5) > 1 + SETTINGS.tolerance
  assert.ok(fewerFails, `n = ${fewer} should not meet both targets`)
})

test('runner sizing returns zero runners for no load and null above the limit', () => {
  assert.deepEqual(sizeRunners({ arrivalsPerMinute: 0, durationMinutes: 5, maxWaitProb: 0.1, maxMeanWait: 1 }), {
    runners: 0,
    load: 0,
    waitProb: 0,
    meanWait: 0,
    utilisation: 0,
  })
  assert.equal(sizeRunners({ arrivalsPerMinute: 50000, durationMinutes: 10, maxWaitProb: 0.1, maxMeanWait: 1 }), null)
})

// MARK: - Machines and scenarios

test('machines round up and runners per machine is at least 1', () => {
  assert.deepEqual(selfHostedCost({ runners: 7, runnersPerMachine: 3, machineMonthly: 75 }), { machines: 3, monthly: 225 })
  assert.deepEqual(selfHostedCost({ runners: 6, runnersPerMachine: 3, machineMonthly: 75 }), { machines: 2, monthly: 150 })
  assert.deepEqual(selfHostedCost({ runners: 0, runnersPerMachine: 3, machineMonthly: 75 }), { machines: 0, monthly: 0 })
  assert.deepEqual(selfHostedCost({ runners: 7, runnersPerMachine: 0, machineMonthly: 75 }), { machines: 7, monthly: 525 })
})

test('scenarioFromForm clamps form inputs and flags invalid values', () => {
  const form = initialForm()
  const s = scenarioFromForm(form)
  assert.equal(s.invalid, false)
  assert.ok(s.sizing)
  assert.equal(scenarioFromForm({ ...form, busyHours: '30', maxWaitProb: '150' }).invalid, false)
  assert.equal(scenarioFromForm({ ...form, duration: '0' }).invalid, true)
})

test('each machine choice sets the cost and count for Mac minis or Linux computers', () => {
  for (const id of ['macmini', 'linux'] as const) {
    const machine = SETTINGS.machines[id]
    const s = scenario({ ...base, minutes: 100000, machineMonthly: machine.monthly, runnersPerMachine: machine.runners })
    assert.ok(s.sizing)
    const expected = Math.ceil(s.sizing.runners / machine.runners)
    assert.equal(s.machines, expected, id)
    assert.equal(s.selfHosted, expected * machine.monthly, id)
  }
})

test('hosted can be cheaper than own machines', () => {
  const s = scenario({ ...base, minutes: 1000, runner: 'linux-4', machineMonthly: 75 })
  close(s.hosted, 12)
  close(s.blacksmith, 8)
  assert.equal(s.bestHosted, 8)
  assert.equal(s.machines, 1)
  assert.equal(s.selfHosted, 75)
  assert.equal(s.savings, -67)
  assert.ok(s.savings < 0)
})

test('default simple scenario and presets are valid', () => {
  const d = SETTINGS.defaults
  const m = SETTINGS.machines[d.machine]
  const simple = scenario({
    minutes: d.minutes,
    runner: SETTINGS.osRunners[d.os],
    duration: d.duration,
    busyDays: d.busyDays,
    busyHours: d.busyHours,
    busyShare: d.busyShare / 100,
    peakFactor: d.peakFactor,
    maxWaitProb: d.maxWaitProb / 100,
    maxMeanWait: d.maxMeanWait,
    machineMonthly: m.monthly,
    runnersPerMachine: m.runners,
  })
  assert.equal(simple.invalid, false)
  assert.ok(simple.sizing)
  assert.ok(simple.savings !== undefined)

  for (const id of Object.keys(SETTINGS.presets) as (keyof typeof SETTINGS.presets)[]) {
    const s = presetScenario(id)
    assert.equal(s.invalid, false, id)
    assert.ok(s.sizing, id)
  }
  assert.equal(SETTINGS.defaultPreset, 'agentHeavy')
})

test('invalid inputs are flagged instead of returning zero runners with 100% saving', () => {
  for (const bad of [
    { duration: 0 },
    { busyDays: 0 },
    { busyHours: 0 },
    { maxWaitProb: 0 },
    { maxMeanWait: 0 },
    { jobsPerMonth: 0 },
  ]) {
    const s = scenario({ ...base, ...bad })
    assert.equal(s.invalid, true, JSON.stringify(bad))
    assert.equal(s.sizing, null, JSON.stringify(bad))
    assert.equal(s.machines, undefined, JSON.stringify(bad))
  }
  const empty = scenario({ ...base, minutes: 0, duration: 0 })
  assert.equal(empty.invalid, false)
  assert.equal(empty.sizing?.runners, 0)
  assert.equal(empty.machines, 0)
  assert.equal(empty.selfHosted, 0)
  assert.equal(empty.savings, 0)
})

// MARK: - Slider

test('slider is logarithmic and rounds to two significant figures', () => {
  assert.equal(sliderToMinutes(0), 1000)
  assert.equal(sliderToMinutes(1000), 500000)
  assert.equal(sliderToMinutes(500), 22000)
  assert.equal(sliderToMinutes(-10), 1000)
  assert.equal(sliderToMinutes(2000), 500000)
  assert.equal(minutesToSlider(1000), 0)
  assert.equal(minutesToSlider(500000), 1000)
  assert.equal(minutesToSlider(500), 0)
  assert.equal(minutesToSlider(1000000), 1000)
})
