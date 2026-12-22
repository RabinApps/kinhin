import { minutesToSlider, scenario, sliderToMinutes, SETTINGS, type MachineID, type Os, type RunnerID, type ScenarioResult } from './ci-cost.ts'
import { int, num } from './ci-cost-format.ts'

/** Form values for the calculator, kept as strings so typing stays natural. */
export interface FormState {
  minutesText: string
  sliderPos: number
  os: Os
  runner: RunnerID
  duration: string
  busyHours: string
  busyDays: string
  busyShare: string
  peakFactor: string
  maxWaitProb: string
  maxMeanWait: string
  machine: MachineID
  machineMonthly: string
  runnersPerMachine: string
}

export function osOf(runnerId: string): Os {
  return (Object.keys(SETTINGS.osRunners) as Os[]).find((os) => runnerId === os || runnerId.startsWith(`${os}-`)) ?? 'linux'
}

export function initialForm(): FormState {
  const d = SETTINGS.defaults
  const m = SETTINGS.machines[d.machine]
  return {
    minutesText: int(d.minutes),
    sliderPos: minutesToSlider(d.minutes),
    os: d.os,
    runner: SETTINGS.osRunners[d.os],
    duration: String(d.duration),
    busyHours: String(d.busyHours),
    busyDays: String(d.busyDays),
    busyShare: String(d.busyShare),
    peakFactor: String(d.peakFactor),
    maxWaitProb: String(d.maxWaitProb),
    maxMeanWait: String(d.maxMeanWait),
    machine: d.machine,
    machineMonthly: String(m.monthly),
    runnersPerMachine: String(m.runners),
  }
}

/** The scenario a form describes, clamped the same way the page has always clamped inputs. */
export function scenarioFromForm(form: FormState): ScenarioResult {
  return scenario({
    minutes: num(form.minutesText),
    runner: form.runner,
    duration: num(form.duration),
    busyDays: num(form.busyDays),
    busyHours: Math.min(num(form.busyHours), 24),
    busyShare: Math.min(num(form.busyShare), 100) / 100,
    peakFactor: num(form.peakFactor),
    maxWaitProb: Math.min(num(form.maxWaitProb), 100) / 100,
    maxMeanWait: num(form.maxMeanWait),
    machineMonthly: num(form.machineMonthly),
    runnersPerMachine: num(form.runnersPerMachine),
  })
}

export { sliderToMinutes }
