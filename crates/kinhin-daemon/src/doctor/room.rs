//! How much fits on the machine: `Capacity.plan` in `ResourceProbe.swift`, for the containers that jobs
//! run in which no route is about.

use kinhin_config::{Config, MACOS_VMS};
use kinhin_core::host::HostResources;
use kinhin_domain::{HostOs, IsolationMode, IsolationPolicy, JobOrigin, RuntimeId};
use kinhin_fleet::PoolWithoutRoom;
use kinhin_schema::rpc::{DoctorReplyCapacity, DoctorReplyCheck, DoctorReplyDiskPressure};

use super::check;
use crate::healing::used_container;

/// The disk one container is planned with when `disk_gb` does not say, as in the engine.
const DISK_PER_CONTAINER_GB: i64 = 8;

/// The same for a VM.
const DISK_PER_VM_GB: i64 = 50;

/// Containers that are all started alike, or VMs.
struct Pool {
    runtime: RuntimeId,
    cpus: i64,
    memory_gb: i64,
    /// How many there may be, whatever there is room for.
    max: i64,
    disk_gb: i64,
}

/// Those of the default runtime. `Capacity.primaryRuntime`: without `runtimes:`, Apple's come before Docker's, and VMs last.
fn pool(os: HostOs, config: &Config) -> Option<Pool> {
    let sized = |own: Option<i64>, usual| config.guest.disk_gb.or(own).unwrap_or(usual).max(0);
    let disk_gb = |own| sized(own, DISK_PER_CONTAINER_GB);
    // Apple's runtime is for a Mac.
    let apple = used_container(config).filter(|_| os == HostOs::MacOs);
    let apple = apple.map(|container| {
        let pool = container.default_pool();
        Pool {
            runtime: RuntimeId::AppleContainer,
            cpus: pool.cpus,
            memory_gb: pool.memory_gb,
            max: pool.max.unwrap_or(i64::MAX),
            disk_gb: disk_gb(pool.disk_gb),
        }
    });
    let docker = config.docker.as_ref().filter(|docker| docker.enabled);
    let docker = docker.map(|docker| Pool {
        runtime: RuntimeId::Docker,
        cpus: docker.cpus,
        memory_gb: docker.memory_gb,
        max: docker.max_slots,
        disk_gb: disk_gb(None),
    });
    let tart = (os == HostOs::MacOs && config.uses_tart()).then(|| Pool {
        runtime: RuntimeId::Tart,
        cpus: config.vm.cpu,
        memory_gb: config.vm.memory_gb,
        // macOS only counts its own.
        max: if config.tart_images().any(kinhin_config::Image::is_linux) {
            i64::MAX
        } else {
            MACOS_VMS
        },
        disk_gb: sized(None, DISK_PER_VM_GB),
    });
    let hyperv = config.enabled_hyperv().filter(|_| os == HostOs::Windows);
    let hyperv = hyperv.map(|hyperv| Pool {
        runtime: RuntimeId::HyperV,
        cpus: hyperv.cpus,
        memory_gb: hyperv.memory_gb,
        max: hyperv.max_slots,
        disk_gb: sized(None, DISK_PER_VM_GB),
    });
    let default = config.runtimes.as_ref().map(|runtimes| runtimes.default);
    let mut pools: Vec<_> = apple.into_iter().chain(docker).chain(tart).chain(hyperv).collect();
    pools.sort_by_key(|pool| default.is_some_and(|default| pool.runtime != default));
    pools.into_iter().next()
}

/// How much fits, for somebody who asks while no daemon runs.
#[derive(Clone, Debug, PartialEq)]
pub struct Room {
    /// The instances and the jobs in them, and what limits them.
    pub capacity: DoctorReplyCapacity,
    /// How many runners an instance has.
    pub runners_each: i64,
    /// The memory of a VM, when the instances are VMs.
    pub vm_memory_gb: Option<i64>,
}

pub(super) fn capacity(os: HostOs, config: &Config, host: &HostResources) -> Option<DoctorReplyCapacity> {
    room(os, config, host).map(|room| room.capacity)
}

pub(crate) fn room(os: HostOs, config: &Config, host: &HostResources) -> Option<Room> {
    let pool = pool(os, config)?;
    let usable_cpu = (i64::from(host.logical_cores) - config.reserve.cpu).max(0);
    let usable_memory = (i64::from(host.memory_gb) - config.reserve.memory_gb).max(0);
    let (disk, free) = (pool.disk_gb, i64::from(host.free_disk_gb));
    let by_cpu = usable_cpu.checked_div(pool.cpus).unwrap_or(0);
    let by_memory = usable_memory.checked_div(pool.memory_gb).unwrap_or(0);
    // Without a size the disk limits nothing.
    let by_disk = free.checked_div(disk).unwrap_or(i64::MAX);
    let room = by_cpu.min(by_memory).min(by_disk);
    let limit = if by_disk == room {
        format!("free disk ({disk} GB per instance, {free} GB free)")
    } else if by_cpu == room {
        format!("cpu (need {} cores per instance, {usable_cpu} usable)", pool.cpus)
    } else {
        format!(
            "memory (need {} GB per instance, {usable_memory} GB usable)",
            pool.memory_gb
        )
    };
    let instances = room.min(pool.max).min(config.fleet.max_runners);
    let runners = runners(config, pool.runtime);
    Some(Room {
        capacity: DoctorReplyCapacity {
            binding_constraint: limit,
            fits: pool.cpus <= usable_cpu && pool.memory_gb <= usable_memory,
            job_slots: instances.saturating_mul(runners),
            max_concurrent: instances,
            runners_per_vm_ignored: config.fleet.runners_per_vm > 1 && runners == 1,
        },
        runners_each: runners,
        vm_memory_gb: (pool.runtime == RuntimeId::Tart).then_some(pool.memory_gb),
    })
}

/// How many runners the engine puts in each instance: one as soon as an account is strict, except in a macOS VM.
fn runners(config: &Config, runtime: RuntimeId) -> i64 {
    if runtime == RuntimeId::Tart && config.shares_strict_vms() {
        return config.fleet.runners_per_vm;
    }
    let modes = config.accounts.iter().map(|account| config.required_isolation(account));
    let strictest = modes.min().unwrap_or(IsolationMode::Strict);
    let policy = IsolationPolicy::new(strictest, false, JobOrigin::Unknown);
    policy.effective_runners_per_vm(config.fleet.runners_per_vm.max(1))
}

/// A row for each pool that can never start an instance here. The engine says it too, but only once a job waits. Swift says
/// it of Apple's containers alone.
pub(super) fn checks(stuck: &[PoolWithoutRoom]) -> Vec<DoctorReplyCheck> {
    let mut rows: Vec<DoctorReplyCheck> = Vec::new();
    for pool in stuck {
        // All VMs have one size, whatever their image is.
        if rows.iter().all(|row| row.detail != pool.reason) {
            let id = format!("room-{}", pool.key);
            rows.push(check(&id, "Room for a runner", false, pool.reason.as_str(), None));
        }
    }
    rows
}

/// Set when the engine would wait for disk space before the next container.
pub(super) fn disk_pressure(os: HostOs, config: &Config, host: &HostResources) -> Option<DoctorReplyDiskPressure> {
    let pool = pool(os, config)?;
    let (instance, reserve) = (pool.disk_gb, config.reserve.disk_gb);
    let free = i64::from(host.free_disk_gb);
    (free < instance.saturating_add(reserve)).then(|| DoctorReplyDiskPressure {
        free_gb: free,
        instance_disk_gb: instance,
        reserve_gb: reserve,
        runtime: pool.runtime.as_str().to_owned(),
    })
}
