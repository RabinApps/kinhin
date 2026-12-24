//! How much fits on the machine: `Capacity.plan` in `ResourceProbe.swift`, for one Docker pool.

use kinhin_config::{Config, Docker};
use kinhin_core::host::HostResources;
use kinhin_domain::{IsolationMode, IsolationPolicy, JobOrigin, RuntimeId};
use kinhin_schema::rpc::{DoctorReplyCapacity, DoctorReplyDiskPressure};

/// The disk one container is planned with when `disk_gb` does not say, as in the engine.
const DISK_PER_CONTAINER_GB: i64 = 8;

fn docker(config: &Config) -> Option<&Docker> {
    config.docker.as_ref().filter(|docker| docker.enabled)
}

fn disk_per_instance(config: &Config) -> i64 {
    config.guest.disk_gb.map_or(DISK_PER_CONTAINER_GB, |size| size.max(0))
}

pub(super) fn capacity(config: &Config, host: &HostResources) -> Option<DoctorReplyCapacity> {
    let docker = docker(config)?;
    let usable_cpu = (i64::from(host.logical_cores) - config.reserve.cpu).max(0);
    let usable_memory = (i64::from(host.memory_gb) - config.reserve.memory_gb).max(0);
    let (disk, free) = (disk_per_instance(config), i64::from(host.free_disk_gb));
    let by_cpu = usable_cpu.checked_div(docker.cpus).unwrap_or(0);
    let by_memory = usable_memory.checked_div(docker.memory_gb).unwrap_or(0);
    // Without a size the disk limits nothing.
    let by_disk = free.checked_div(disk).unwrap_or(i64::MAX);
    let room = by_cpu.min(by_memory).min(by_disk);
    let limit = if by_disk == room {
        format!("free disk ({disk} GB per VM, {free} GB free)")
    } else if by_cpu == room {
        format!("cpu (need {} cores per VM, {usable_cpu} usable)", docker.cpus)
    } else {
        format!(
            "memory (need {} GB per VM, {usable_memory} GB usable)",
            docker.memory_gb
        )
    };
    let instances = room.min(docker.max_slots).min(config.fleet.max_runners);
    let runners = runners(config);
    Some(DoctorReplyCapacity {
        binding_constraint: limit,
        fits: docker.cpus <= usable_cpu && docker.memory_gb <= usable_memory,
        job_slots: instances.saturating_mul(runners),
        max_concurrent: instances,
        runners_per_vm_ignored: config.fleet.runners_per_vm > 1 && runners == 1,
    })
}

/// How many runners the engine puts in each container: one as soon as an account is strict.
fn runners(config: &Config) -> i64 {
    let modes = config.accounts.iter().map(|account| config.required_isolation(account));
    let strictest = modes.min().unwrap_or(IsolationMode::Strict);
    let policy = IsolationPolicy::new(strictest, false, JobOrigin::Unknown);
    policy.effective_runners_per_vm(config.fleet.runners_per_vm.max(1))
}

/// Set when the engine would wait for disk space before the next container.
pub(super) fn disk_pressure(config: &Config, host: &HostResources) -> Option<DoctorReplyDiskPressure> {
    docker(config)?;
    let (instance, reserve) = (disk_per_instance(config), config.reserve.disk_gb);
    let free = i64::from(host.free_disk_gb);
    (free < instance.saturating_add(reserve)).then(|| DoctorReplyDiskPressure {
        free_gb: free,
        instance_disk_gb: instance,
        reserve_gb: reserve,
        runtime: RuntimeId::Docker.as_str().to_owned(),
    })
}
