// Machine prices, host capacity and Kinhin's runtime limits for the CI cost
// calculator (/calculator). Pure data and functions, no DOM, so
// src/lib/ci-cost-machines.test.ts can check them under node --test.

import type { Os } from './ci-cost.ts'

export type HostOS = 'macos' | 'linux'
export type RuntimeID = 'tart-macos' | 'tart-linux' | 'appleContainer' | 'docker'

export interface RuntimeDef {
  label: string
  os: Exclude<Os, 'windows'>
  hosts: HostOS[]
  minRamGb: number
  defaultVcpu: number
  defaultRamGb: number
  hint: string
}

export const RUNTIMES: Record<RuntimeID, RuntimeDef> = {
  'tart-macos': {
    label: 'Tart macOS VM',
    os: 'macos',
    hosts: ['macos'],
    minRamGb: 2,
    defaultVcpu: 4,
    defaultRamGb: 8,
    hint: 'macOS jobs only. Up to 2 VMs per Mac, and up to 8 runners per VM.',
  },
  'tart-linux': {
    label: 'Tart Linux VM',
    os: 'linux',
    hosts: ['macos'],
    minRamGb: 2,
    defaultVcpu: 4,
    defaultRamGb: 8,
    hint: 'Linux VM on Tart. One runner per VM.',
  },
  appleContainer: {
    label: 'Apple container',
    os: 'linux',
    hosts: ['macos'],
    minRamGb: 2,
    defaultVcpu: 4,
    defaultRamGb: 8,
    hint: 'Linux containers on a Mac. At least 2 GB RAM.',
  },
  docker: {
    label: 'Docker',
    os: 'linux',
    hosts: ['macos', 'linux'],
    minRamGb: 1,
    defaultVcpu: 2,
    defaultRamGb: 4,
    hint: 'Linux containers. On a Mac, set isolation: shared.',
  },
}

export const RUNTIME_ORDER: RuntimeID[] = ['tart-macos', 'tart-linux', 'appleContainer', 'docker']

export const MACHINE_SETTINGS = {
  // The date the Apple and Linux machine prices below were checked.
  hostPricesChecked: '2026-12-22',
  // Kinhin's default reserve: CPU cores and GB of RAM kept free on the host.
  defaultReserve: { cpu: 2, ramGb: 4 },
  // Apple allows two concurrent macOS VMs per Mac, whatever the hardware.
  macosVmCap: 2,
  // Kinhin's default docker.max_slots.
  dockerSlotCap: 8,
  // Kinhin's runners_per_vm limit (1 to 8).
  runnersPerVmMax: 8,
  // Default finance term in months at 0% APR.
  financeMonths: 12,
  sources: {
    appleStore: { label: 'Apple Mac mini store', url: 'https://www.apple.com/shop/buy-mac/mac-mini' },
    appleNewsroom: {
      label: 'Apple announcement',
      url: 'https://www.apple.com/newsroom/2026/08/apple-unveils-a-more-powerful-mac-mini-featuring-the-all-new-m6-and-m5-pro/',
    },
    ms01: { label: 'Minisforum MS-01 SE', url: 'https://www.amazon.com/dp/B0HJRT7TDR' },
    k8plus: { label: 'GMKtec K8 Plus', url: 'https://www.gmktec.com/products/gmktec-nucbox-k8-plus-mini-pc-amd-ryzen%E2%84%A2-7-8845hs' },
    um890: { label: 'Minisforum UM890 Pro', url: 'https://store.minisforum.com/products/minisforum-um890pro-mini-pc' },
  },
} as const

export type SourceKey = keyof typeof MACHINE_SETTINGS.sources

export type HostPresetID =
  | 'macMiniM6Base'
  | 'macMiniM6_32'
  | 'macMiniM5Pro15'
  | 'macMiniM5Pro18_24'
  | 'macMiniM5Pro18_64_512'
  | 'macMiniM5Pro18_64_1TB'
  | 'linuxMs01'
  | 'linuxK8Plus'
  | 'linuxUm890'

export interface HostPreset {
  id: HostPresetID
  label: string
  short: string
  os: HostOS
  cpu: number
  ramGb: number
  storageGb: number
  upfront: number
  source: SourceKey
  note: string
}

/** Apple US list prices and Linux mini PC example street prices, checked 22 December 2026. */
export const HOST_PRESETS: HostPreset[] = [
  {
    id: 'macMiniM6Base',
    label: 'Mac mini M6, 12-core, 16 GB / 256 GB',
    short: 'Mac mini',
    os: 'macos',
    cpu: 12,
    ramGb: 16,
    storageGb: 256,
    upfront: 899,
    source: 'appleStore',
    note: 'Apple list price.',
  },
  {
    id: 'macMiniM6_32',
    label: 'Mac mini M6, 12-core, 32 GB / 1 TB',
    short: 'Mac mini',
    os: 'macos',
    cpu: 12,
    ramGb: 32,
    storageGb: 1024,
    upfront: 1799,
    source: 'appleStore',
    note: 'Apple list price.',
  },
  {
    id: 'macMiniM5Pro15',
    label: 'Mac mini M5 Pro, 15-core, 24 GB / 512 GB',
    short: 'Mac mini',
    os: 'macos',
    cpu: 15,
    ramGb: 24,
    storageGb: 512,
    upfront: 1699,
    source: 'appleStore',
    note: 'Apple list price.',
  },
  {
    id: 'macMiniM5Pro18_24',
    label: 'Mac mini M5 Pro, 18-core, 24 GB / 512 GB',
    short: 'Mac mini',
    os: 'macos',
    cpu: 18,
    ramGb: 24,
    storageGb: 512,
    upfront: 1899,
    source: 'appleStore',
    note: 'Apple list price.',
  },
  {
    id: 'macMiniM5Pro18_64_512',
    label: 'Mac mini M5 Pro, 18-core, 64 GB / 512 GB',
    short: 'Mac mini',
    os: 'macos',
    cpu: 18,
    ramGb: 64,
    storageGb: 512,
    upfront: 2899,
    source: 'appleStore',
    note: 'Apple list price.',
  },
  {
    id: 'macMiniM5Pro18_64_1TB',
    label: 'Mac mini M5 Pro, 18-core, 64 GB / 1 TB',
    short: 'Mac mini',
    os: 'macos',
    cpu: 18,
    ramGb: 64,
    storageGb: 1024,
    upfront: 3199,
    source: 'appleStore',
    note: 'Apple list price.',
  },
  {
    id: 'linuxMs01',
    label: 'Linux mini PC: MS-01 SE, 12-core, 32 GB / 1 TB',
    short: 'Linux mini PC',
    os: 'linux',
    cpu: 12,
    ramGb: 32,
    storageGb: 1024,
    upfront: 775,
    source: 'ms01',
    note: 'Example street price.',
  },
  {
    id: 'linuxK8Plus',
    label: 'Linux mini PC: K8 Plus, 8-core, 32 GB / 1 TB',
    short: 'Linux mini PC',
    os: 'linux',
    cpu: 8,
    ramGb: 32,
    storageGb: 1024,
    upfront: 920,
    source: 'k8plus',
    note: 'Example sale price, about $920.',
  },
  {
    id: 'linuxUm890',
    label: 'Linux mini PC: UM890 Pro, 8-core, 64 GB / 1 TB',
    short: 'Linux mini PC',
    os: 'linux',
    cpu: 8,
    ramGb: 64,
    storageGb: 1024,
    upfront: 1575,
    source: 'um890',
    note: 'Example sale price.',
  },
]

export function hostPreset(id: HostPresetID): HostPreset {
  return HOST_PRESETS.find((preset) => preset.id === id) ?? HOST_PRESETS[0]
}

export interface RunnerRow {
  runtime: RuntimeID
  count: number
  vcpu: number
  ramGb: number
  runnersPerVm?: number
}

export type NormalizedRunnerRow = Required<RunnerRow>

export interface FitInput {
  host: { os: HostOS; cpu: number; ramGb: number }
  reserve: { cpu: number; ramGb: number }
  rows: RunnerRow[]
}

export interface FitResult {
  usableCpu: number
  usableRamGb: number
  usedCpu: number
  usedRamGb: number
  overCpu: number
  overRamGb: number
  macosVms: number
  macosVmCap: number
  dockerSlots: number
  dockerSlotCap: number
  incompatible: RuntimeID[]
  runners: Record<Os, number>
  room: Record<RuntimeID, number>
  fits: boolean
  valid: boolean
}

export function defaultRunnerRow(runtime: RuntimeID): RunnerRow {
  const d = RUNTIMES[runtime]
  return { runtime, count: 0, vcpu: d.defaultVcpu, ramGb: d.defaultRamGb, runnersPerVm: 1 }
}

function normalizeRow(row: RunnerRow): NormalizedRunnerRow {
  const d = RUNTIMES[row.runtime]
  const count = Math.max(0, Math.floor(Number.isFinite(row.count) ? row.count : 0))
  const vcpu = Math.max(1, Math.floor(Number.isFinite(row.vcpu) ? row.vcpu : d.defaultVcpu))
  const ramGb = Math.max(d.minRamGb, Math.floor(Number.isFinite(row.ramGb) ? row.ramGb : d.defaultRamGb))
  const rawRunnersPerVm = row.runnersPerVm ?? 1
  const runnersPerVm = row.runtime === 'tart-macos'
    ? Math.min(MACHINE_SETTINGS.runnersPerVmMax, Math.max(1, Math.floor(Number.isFinite(rawRunnersPerVm) ? rawRunnersPerVm : 1)))
    : 1
  return { runtime: row.runtime, count, vcpu, ramGb, runnersPerVm }
}

function normalizedRows(rows: RunnerRow[]): NormalizedRunnerRow[] {
  return RUNTIME_ORDER.map((runtime) => normalizeRow(rows.find((row) => row.runtime === runtime) ?? defaultRunnerRow(runtime)))
}

/** Kinhin's host capacity check: usable host minus reserve, OS compatibility and runtime limits. */
export function fitSetup(input: FitInput): FitResult {
  const host = {
    os: input.host.os,
    cpu: Math.max(0, Math.floor(Number.isFinite(input.host.cpu) ? input.host.cpu : 0)),
    ramGb: Math.max(0, Math.floor(Number.isFinite(input.host.ramGb) ? input.host.ramGb : 0)),
  }
  const reserve = {
    cpu: Math.max(0, Math.floor(Number.isFinite(input.reserve.cpu) ? input.reserve.cpu : 0)),
    ramGb: Math.max(0, Math.floor(Number.isFinite(input.reserve.ramGb) ? input.reserve.ramGb : 0)),
  }
  const usableCpu = Math.max(0, host.cpu - reserve.cpu)
  const usableRamGb = Math.max(0, host.ramGb - reserve.ramGb)
  const rows = normalizedRows(input.rows)
  let usedCpu = 0
  let usedRamGb = 0
  let macosVms = 0
  let dockerSlots = 0
  const incompatible: RuntimeID[] = []
  const runners: Record<Os, number> = { linux: 0, windows: 0, macos: 0 }

  for (const row of rows) {
    usedCpu += row.count * row.vcpu
    usedRamGb += row.count * row.ramGb
    const compatible = RUNTIMES[row.runtime].hosts.includes(host.os)
    if (row.count > 0 && !compatible) incompatible.push(row.runtime)
    if (row.runtime === 'tart-macos') {
      macosVms += row.count
      if (host.os === 'macos') runners.macos += row.count * row.runnersPerVm
    } else if (row.runtime === 'docker') {
      dockerSlots += row.count
      if (compatible) runners.linux += row.count
    } else if (compatible) {
      runners.linux += row.count
    }
  }

  const overCpu = Math.max(0, usedCpu - usableCpu)
  const overRamGb = Math.max(0, usedRamGb - usableRamGb)
  const fits = overCpu === 0 && overRamGb === 0
  const valid = fits
    && macosVms <= MACHINE_SETTINGS.macosVmCap
    && dockerSlots <= MACHINE_SETTINGS.dockerSlotCap
    && incompatible.length === 0

  const remainingCpu = Math.max(0, usableCpu - usedCpu)
  const remainingRamGb = Math.max(0, usableRamGb - usedRamGb)
  const room = {} as Record<RuntimeID, number>
  for (const row of rows) {
    const compatible = RUNTIMES[row.runtime].hosts.includes(host.os)
    let n = compatible ? Math.min(Math.floor(remainingCpu / row.vcpu), Math.floor(remainingRamGb / row.ramGb)) : 0
    if (row.runtime === 'tart-macos') n = Math.min(n, Math.max(0, MACHINE_SETTINGS.macosVmCap - macosVms))
    if (row.runtime === 'docker') n = Math.min(n, Math.max(0, MACHINE_SETTINGS.dockerSlotCap - dockerSlots))
    room[row.runtime] = Math.max(0, n)
  }

  return {
    usableCpu,
    usableRamGb,
    usedCpu,
    usedRamGb,
    overCpu,
    overRamGb,
    macosVms,
    macosVmCap: MACHINE_SETTINGS.macosVmCap,
    dockerSlots,
    dockerSlotCap: MACHINE_SETTINGS.dockerSlotCap,
    incompatible,
    runners,
    room,
    fits,
    valid,
  }
}

export function financeMonths(months: number): number {
  return Math.max(1, Math.floor(Number.isFinite(months) ? months : 1))
}

export function financeMonthly(upfront: number, months: number): number {
  return (Number.isFinite(upfront) ? Math.max(0, upfront) : 0) / financeMonths(months)
}

export interface MachinePlanInput {
  os: Os
  neededRunners: number | null
  bestHosted: number
  hostMonthly: number
  fit: FitResult
}

export type MachineUnavailableReason = 'invalid' | 'windows' | 'not-fit' | 'no-runners'

export interface MachinePlan {
  available: boolean
  reason: MachineUnavailableReason | null
  runnersPerMachine: number
  machines: number
  monthly: number
  savings: number
}

/** How many machines the chosen setup needs for the runner count, or why it cannot serve the jobs. */
export function machinePlan({ os, neededRunners, bestHosted, hostMonthly, fit }: MachinePlanInput): MachinePlan {
  const runnersPerMachine = fit.runners[os]
  const unavailable = (reason: MachineUnavailableReason): MachinePlan => ({
    available: false,
    reason,
    runnersPerMachine,
    machines: 0,
    monthly: 0,
    savings: 0,
  })
  if (neededRunners === null) return unavailable('invalid')
  if (os === 'windows') return unavailable('windows')
  if (!fit.valid) return unavailable('not-fit')
  if (runnersPerMachine <= 0) return unavailable('no-runners')
  const machines = neededRunners > 0 ? Math.ceil(neededRunners / runnersPerMachine) : 0
  const monthly = machines * hostMonthly
  return { available: true, reason: null, runnersPerMachine, machines, monthly, savings: bestHosted - monthly }
}

export type SetupPresetID = 'linuxContainers' | 'macosOnly' | 'mixed' | 'mixed18'

export interface SetupPreset {
  id: SetupPresetID
  label: string
  hostPreset: HostPresetID
  os: Os | 'mixed'
  rows: RunnerRow[]
}

function setupRows(active: RunnerRow[]): RunnerRow[] {
  return RUNTIME_ORDER.map((runtime) => {
    const row = active.find((item) => item.runtime === runtime)
    if (row) return { ...row, runnersPerVm: runtime === 'tart-macos' ? (row.runnersPerVm ?? 1) : 1 }
    return defaultRunnerRow(runtime)
  })
}

export const SETUP_PRESETS: SetupPreset[] = [
  {
    id: 'linuxContainers',
    label: 'Linux containers',
    hostPreset: 'macMiniM6Base',
    os: 'linux',
    rows: setupRows([{ runtime: 'appleContainer', count: 3, vcpu: 2, ramGb: 4 }]),
  },
  {
    id: 'macosOnly',
    label: 'macOS only',
    hostPreset: 'macMiniM5Pro18_64_1TB',
    os: 'macos',
    rows: setupRows([{ runtime: 'tart-macos', count: 2, vcpu: 6, ramGb: 16, runnersPerVm: 2 }]),
  },
  {
    id: 'mixed',
    label: 'Mixed setup',
    hostPreset: 'macMiniM5Pro15',
    os: 'mixed',
    rows: setupRows([
      { runtime: 'tart-macos', count: 1, vcpu: 4, ramGb: 12, runnersPerVm: 2 },
      { runtime: 'appleContainer', count: 2, vcpu: 2, ramGb: 4 },
    ]),
  },
  {
    id: 'mixed18',
    label: '18-core / 64 GB mixed',
    hostPreset: 'macMiniM5Pro18_64_512',
    os: 'mixed',
    rows: setupRows([
      { runtime: 'tart-macos', count: 2, vcpu: 6, ramGb: 16, runnersPerVm: 1 },
      { runtime: 'appleContainer', count: 1, vcpu: 3, ramGb: 16 },
      { runtime: 'docker', count: 1, vcpu: 1, ramGb: 2 },
    ]),
  },
]

export const DEFAULT_SETUP_PRESET: SetupPresetID = 'linuxContainers'

export function setupPreset(id: SetupPresetID): SetupPreset {
  return SETUP_PRESETS.find((preset) => preset.id === id) ?? SETUP_PRESETS[0]
}
