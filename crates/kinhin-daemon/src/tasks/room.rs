//! How many instances fit on this machine. `Capacity.plan`.

use kinhin_config::{Config, Docker};
use kinhin_core::host::HostResources;

/// The disk one container is planned with when the config does not say, in GB. `ResourceProbe.defaultDiskPerVM`.
const DISK_GB: i64 = 8;

/// How many containers of the size in `docker` fit on `host`, or what there is too little of for one.
pub(super) fn room(config: &Config, docker: &Docker, host: &HostResources) -> Result<usize, String> {
    let (cpus, memory) = (docker.cpus, docker.memory_gb);
    let usable = |has: u32, reserve: i64| i64::from(has).saturating_sub(reserve).max(0);
    let usable_cpus = usable(host.logical_cores, config.reserve.cpu);
    let usable_memory = usable(host.memory_gb, config.reserve.memory_gb);
    let (disk, free) = (config.guest.disk_gb.unwrap_or(DISK_GB), host.free_disk_gb);
    // Nothing fits when the size is 0, but a disk of 0 is one that does not matter.
    let fit = |has: i64, one: i64| has.checked_div(one).unwrap_or(0).max(0);
    let limits = [
        (
            fit(usable_cpus, cpus),
            format!("cpu (need {cpus} cores per instance, {usable_cpus} usable)"),
        ),
        (
            fit(usable_memory, memory),
            format!("memory (need {memory} GB per instance, {usable_memory} GB usable)"),
        ),
        (
            if disk > 0 { fit(free.into(), disk) } else { i64::MAX },
            format!("free disk ({disk} GB per instance, {free} GB free)"),
        ),
        (
            config.fleet.max_runners,
            format!("max_runners ({})", config.fleet.max_runners),
        ),
    ];
    let count = limits.iter().map(|(count, _)| *count).min().unwrap_or(0);
    let short = limits.into_iter().find(|(count, _)| *count <= 0);
    short.map_or_else(|| Ok(usize::try_from(count).unwrap_or(usize::MAX)), |(_, why)| Err(why))
}

#[cfg(test)]
mod tests {
    use kinhin_config::{Facts, Machine, load};
    use kinhin_domain::{HostArch, HostFacts, HostOs, InstanceNaming, OsVersion};

    use super::*;
    use crate::tasks::usual_docker;

    fn config(more: &str) -> Config {
        let facts = Facts {
            host: HostFacts {
                os: HostOs::Linux,
                arch: HostArch::X86_64,
                memory_gb: 64,
                os_version: OsVersion {
                    major: 6,
                    minor: 0,
                    patch: 0,
                },
            },
            naming: &InstanceNaming::default(),
            home: "/home/me",
            support_directory: "/home/me/kinhin",
            time_zone: "UTC",
            probe: &Machine,
        };
        let text = format!("docker: {{image: runner}}\nreserve: {{cpu: 2, memory_gb: 4}}\n{more}");
        load(&text, &facts).unwrap().config
    }

    /// With this many cores, GB of memory and GB of free disk.
    fn count(config: &Config, [logical_cores, memory_gb, free_disk_gb]: [u32; 3]) -> Result<usize, String> {
        let host = HostResources {
            logical_cores,
            memory_gb,
            free_disk_gb,
            arch: HostArch::X86_64,
        };
        room(config, &usual_docker(), &host)
    }

    #[test]
    fn the_scarcest_thing_decides() {
        let nine = config("max_runners: 9");
        assert_eq!(count(&nine, [6, 100, 100]), Ok(2));
        assert_eq!(count(&nine, [100, 16, 100]), Ok(3));
        assert_eq!(count(&nine, [100, 100, 32]), Ok(4));
        assert_eq!(count(&nine, [100, 100, 100]), Ok(9));
        let no_disk = config("max_runners: 9\ndisk_gb: 0");
        assert_eq!(count(&no_disk, [8, 100, 0]), Ok(3));
    }

    #[test]
    fn what_there_is_too_little_of_is_named() {
        let short = |host| count(&config("max_runners: 9"), host).unwrap_err();
        assert_eq!(short([1, 100, 100]), "cpu (need 2 cores per instance, 0 usable)");
        assert_eq!(short([8, 7, 100]), "memory (need 4 GB per instance, 3 GB usable)");
        assert_eq!(short([8, 100, 7]), "free disk (8 GB per instance, 7 GB free)");
    }
}
