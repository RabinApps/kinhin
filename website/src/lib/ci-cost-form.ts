import { minutesToSlider, scenario, sliderToMinutes, SETTINGS, type Os, type RunnerID, type ScenarioResult } from './ci-cost.ts'
import {
  DEFAULT_SETUP_PRESET,
  defaultRunnerRow,
  financeMonthly,
  financeMonths,
  fitSetup,
  hostPreset,
  MACHINE_SETTINGS,
  machinePlan,
  RUNTIME_ORDER,
  setupPreset,
  type FitInput,
  type FitResult,
  type HostOS,
  type HostPresetID,
  type MachinePlan,
  type RunnerRow,
  type RuntimeID,
  type SetupPresetID,
} from './ci-cost-machines.ts'
import { int, num } from './ci-cost-format.ts'

export interface RunnerForm {
  count: string
  vcpu: string
  ramGb: string
  runnersPerVm: string
}

export type RunnersForm = Record<RuntimeID, RunnerForm>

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
  setupPreset: SetupPresetID | 'custom'
  hostPreset: HostPresetID | 'custom'
  hostOs: HostOS
  hostCpu: string
  hostRamGb: string
  hostStorageGb: string
  upfront: string
  financeMonths: string
  reserveCpu: string
  reserveRamGb: string
  runners: RunnersForm
}

export interface CalculatorResult extends ScenarioResult {
  fit: FitResult
  plan: MachinePlan
  hostMonthly: number
  financeMonths: number
  upfront: number
}

export function osOf(runnerId: string): Os {
  return (Object.keys(SETTINGS.osRunners) as Os[]).find((os) => runnerId === os || runnerId.startsWith(`${os}-`)) ?? 'linux'
}

function runnerForm(row: RunnerRow): RunnerForm {
  return {
    count: String(row.count),
    vcpu: String(row.vcpu),
    ramGb: String(row.ramGb),
    runnersPerVm: String(row.runnersPerVm ?? 1),
  }
}

export function rowsForm(rows: RunnerRow[]): RunnersForm {
  const form = {} as RunnersForm
  for (const runtime of RUNTIME_ORDER) {
    const row = rows.find((item) => item.runtime === runtime)
    form[runtime] = runnerForm(row ?? defaultRunnerRow(runtime))
  }
  return form
}

/** Move active Apple containers to Docker slots when Docker is empty and the host is Linux. */
export function moveAppleContainersToDocker(runners: RunnersForm): RunnersForm {
  const apple = runners.appleContainer
  const docker = runners.docker
  if (Math.floor(num(apple.count)) <= 0 || Math.floor(num(docker.count)) > 0) return runners
  return {
    ...runners,
    appleContainer: { ...apple, count: '0' },
    docker: { ...docker, count: apple.count, vcpu: apple.vcpu, ramGb: apple.ramGb, runnersPerVm: '1' },
  }
}

export function hostOsPatch(hostOs: HostOS, current: FormState): Partial<FormState> {
  const patch: Partial<FormState> = { hostOs, hostPreset: 'custom', setupPreset: 'custom' }
  if (hostOs === 'linux' && current.hostOs !== 'linux') patch.runners = moveAppleContainersToDocker(current.runners)
  return patch
}

export function hostPresetPatch(id: HostPresetID | 'custom', current?: FormState): Partial<FormState> {
  if (id === 'custom') return { hostPreset: 'custom', setupPreset: 'custom' }
  const preset = hostPreset(id)
  const patch: Partial<FormState> = {
    setupPreset: 'custom',
    hostPreset: preset.id,
    hostOs: preset.os,
    hostCpu: String(preset.cpu),
    hostRamGb: String(preset.ramGb),
    hostStorageGb: String(preset.storageGb),
    upfront: String(preset.upfront),
  }
  if (current && preset.os === 'linux') patch.runners = moveAppleContainersToDocker(current.runners)
  return patch
}

export function setupPresetPatch(id: SetupPresetID | 'custom', currentOs: Os = 'linux'): Partial<FormState> {
  if (id === 'custom') return { setupPreset: 'custom' }
  const preset = setupPreset(id)
  const host = hostPreset(preset.hostPreset)
  const os: Os = preset.os === 'mixed' ? (currentOs === 'windows' ? 'linux' : currentOs) : preset.os
  return {
    setupPreset: preset.id,
    hostPreset: host.id,
    hostOs: host.os,
    hostCpu: String(host.cpu),
    hostRamGb: String(host.ramGb),
    hostStorageGb: String(host.storageGb),
    upfront: String(host.upfront),
    reserveCpu: String(MACHINE_SETTINGS.defaultReserve.cpu),
    reserveRamGb: String(MACHINE_SETTINGS.defaultReserve.ramGb),
    runners: rowsForm(preset.rows),
    os,
    runner: SETTINGS.osRunners[os],
  }
}

/** Pick a matching setup preset when the chosen job OS has no runners in the current setup. */
export function setupForJobOs(os: Os, form: FormState): Partial<FormState> {
  if (os === 'windows') return {}
  if (fitFromForm(form).runners[os] > 0) return {}
  return setupPresetPatch(os === 'macos' ? 'macosOnly' : 'linuxContainers', os)
}

export function initialForm(): FormState {
  const d = SETTINGS.defaults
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
    financeMonths: String(MACHINE_SETTINGS.financeMonths),
    reserveCpu: String(MACHINE_SETTINGS.defaultReserve.cpu),
    reserveRamGb: String(MACHINE_SETTINGS.defaultReserve.ramGb),
    ...setupPresetPatch(DEFAULT_SETUP_PRESET, d.os),
  } as FormState
}

/** Parse the host and runner setup from the form, keeping Kinhin's minimum shapes. */
export function setupInputFromForm(form: FormState): FitInput {
  const rows: RunnerRow[] = RUNTIME_ORDER.map((runtime) => {
    const row = form.runners[runtime]
    return {
      runtime,
      count: Math.max(0, Math.floor(num(row.count))),
      vcpu: Math.max(1, Math.floor(num(row.vcpu))),
      ramGb: Math.floor(num(row.ramGb)),
      runnersPerVm: runtime === 'tart-macos' ? Math.min(MACHINE_SETTINGS.runnersPerVmMax, Math.max(1, Math.floor(num(row.runnersPerVm)))) : 1,
    }
  })
  return {
    host: {
      os: form.hostOs,
      cpu: Math.floor(num(form.hostCpu)),
      ramGb: Math.floor(num(form.hostRamGb)),
    },
    reserve: {
      cpu: Math.floor(num(form.reserveCpu)),
      ramGb: Math.floor(num(form.reserveRamGb)),
    },
    rows,
  }
}

export function fitFromForm(form: FormState): FitResult {
  return fitSetup(setupInputFromForm(form))
}

/** The whole calculation a form describes: hosted cost, runner sizing and the machine setup. */
export function scenarioFromForm(form: FormState): CalculatorResult {
  const base = scenario({
    minutes: num(form.minutesText),
    runner: form.runner,
    duration: num(form.duration),
    busyDays: num(form.busyDays),
    busyHours: Math.min(num(form.busyHours), 24),
    busyShare: Math.min(num(form.busyShare), 100) / 100,
    peakFactor: num(form.peakFactor),
    maxWaitProb: Math.min(num(form.maxWaitProb), 100) / 100,
    maxMeanWait: num(form.maxMeanWait),
  })
  const fit = fitFromForm(form)
  const upfront = num(form.upfront)
  const term = financeMonths(num(form.financeMonths))
  const hostMonthly = financeMonthly(upfront, term)
  const plan = machinePlan({
    os: form.os,
    neededRunners: base.sizing ? base.sizing.runners : null,
    bestHosted: base.bestHosted,
    hostMonthly,
    fit,
  })
  return { ...base, fit, plan, hostMonthly, financeMonths: term, upfront }
}

export { sliderToMinutes }
