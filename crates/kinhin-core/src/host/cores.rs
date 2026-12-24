//! How many cores a Linux host may use, counted as Foundation counts them (`ProcessInfo.activeProcessorCount`).

const QUOTA: &str = "/sys/fs/cgroup/cpu/cpu.cfs_quota_us";
const PERIOD: &str = "/sys/fs/cgroup/cpu/cpu.cfs_period_us";
const ALLOWED: &str = "/sys/fs/cgroup/cpuset/cpuset.cpus";
const ONLINE: &str = "/sys/devices/system/cpu/online";

/// The first of these that `read` finds: the share of processor time a control group of version 1 may use, rounded up to
/// whole cores; the cores it may run on; the cores that are switched on. `None` when there is none of them.
pub(super) fn logical_cores(read: impl Fn(&str) -> Option<String>) -> Option<u32> {
    let first_line = |path| read(path).and_then(|text| text.lines().find(|line| !line.is_empty()).map(str::to_owned));
    // No limit is written as -1, which is no `u64`.
    let positive = |path| first_line(path)?.parse::<u64>().ok().filter(|number| *number > 0);
    let quota = || Some(positive(QUOTA)?.div_ceil(positive(PERIOD)?));
    // Only the first range counts, as in Foundation: `0-3,8-11` gives 4.
    let allowed = || first_line(ALLOWED)?.split(',').next().and_then(range_length);
    let online = || first_line(ONLINE)?.split(',').map(range_length).sum();
    let cores = quota().or_else(allowed).or_else(online)?;
    Some(u32::try_from(cores).unwrap_or(u32::MAX))
}

/// How many numbers `3` or `0-3` stands for.
fn range_length(range: &str) -> Option<u64> {
    let (first, last) = range.split_once('-').unwrap_or((range, range));
    let above_first = last.parse::<u32>().ok()?.checked_sub(first.parse().ok()?)?;
    Some(u64::from(above_first) + 1)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn cores(files: &[(&str, &str)]) -> Option<u32> {
        logical_cores(|path| {
            let file = files.iter().find(|(name, _)| *name == path);
            file.map(|(_, text)| (*text).to_owned())
        })
    }

    #[test]
    fn without_limits_the_cores_that_are_switched_on_count() {
        for (online, expected) in [
            ("0\n", Some(1)),
            ("0-7\n", Some(8)),
            ("0-3,6,8-9\n", Some(7)),
            ("\n", None),
            ("7-0\n", None),
            ("0-3,x\n", None),
            ("x-3\n", None),
        ] {
            assert_eq!(cores(&[(ONLINE, online)]), expected, "{online:?}");
        }
        assert_eq!(cores(&[]), None);
    }

    #[test]
    fn a_share_of_processor_time_is_rounded_up_to_whole_cores() {
        for (quota, period, expected) in [
            ("200000\n", "100000\n", 2),
            ("150000\n", "100000\n", 2),
            ("1000\n", "100000\n", 1),
            ("18446744073709551615\n", "1\n", u32::MAX),
            // No limit, or nothing that makes sense.
            ("-1\n", "100000\n", 8),
            ("0\n", "100000\n", 8),
            ("200000\n", "0\n", 8),
            ("max\n", "100000\n", 8),
        ] {
            let files = [(QUOTA, quota), (PERIOD, period), (ONLINE, "0-7\n")];
            assert_eq!(cores(&files), Some(expected), "{quota:?} of {period:?}");
        }
        assert_eq!(cores(&[(QUOTA, "200000\n"), (ONLINE, "0-7\n")]), Some(8), "no period");
    }

    #[test]
    fn the_cores_a_container_may_run_on_come_after_its_share_of_time() {
        for (allowed, expected) in [("0-3\n", 4), ("2\n", 1), ("0-3,8-11\n", 4), ("", 8), ("x\n", 8)] {
            let files = [(ALLOWED, allowed), (ONLINE, "0-7\n")];
            assert_eq!(cores(&files), Some(expected), "{allowed:?}");
        }
        let both = [(QUOTA, "100000"), (PERIOD, "100000"), (ALLOWED, "0-3")];
        assert_eq!(cores(&both), Some(1));
    }
}
