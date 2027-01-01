//! The CPU and memory in use by the VMs. `TartController+Usage.swift` and `UsageSampler.swift`.

use std::collections::{BTreeMap, BTreeSet};
use std::path::Path;
use std::sync::PoisonError;
use std::time::Duration;

use kinhin_core::command::Command;
use kinhin_domain::{InstanceId, ResourceUsage, RuntimeError};
use tokio::time::Instant;
use tokio_util::sync::CancellationToken;

use super::TartRuntime;
use crate::tool::Tool;

/// The process that macOS runs a VM in. `tart run` only talks to it, and its own numbers say nothing about the VM.
const VM_PROCESS: &str = "com.apple.Virtualization.VirtualMachine";
const TIMEOUT: Duration = Duration::from_secs(15);
/// Prints the size of a page and how many there are of each kind. Only a Mac has these commands.
const GUEST_MEMORY: &str = "sysctl -n hw.pagesize; vm_stat";
const GUEST_TIMEOUT: Duration = Duration::from_secs(5);
/// Far more than they print. The VM may be hostile.
const GUEST_OUTPUT: usize = 64 * 1024;
const MEBIBYTE: i64 = 1_048_576;

/// A line of `ps -axo pid=,rss=,time=,command=`.
#[derive(Clone, Debug, PartialEq)]
struct Process {
    pid: u32,
    memory_kb: i64,
    cpu_seconds: f64,
    command: String,
}

impl TartRuntime {
    /// What each running VM of this fleet uses now. Processes only count their CPU time, so the first look at a VM gives
    /// no percentage.
    pub(super) async fn measure(
        &self,
        cancel: &CancellationToken,
    ) -> Result<BTreeMap<InstanceId, ResourceUsage>, RuntimeError> {
        let tart = self.tool()?;
        let vms = self.vms(cancel).await?;
        let sizes: BTreeMap<_, _> = vms
            .iter()
            .filter(|vm| vm.is_running())
            .filter_map(|vm| Some((self.naming.existing_instance_id(&vm.name).ok()?, vm.size_gb)))
            .collect();
        if sizes.is_empty() {
            return Ok(BTreeMap::new());
        }
        let ps = Tool::new("/bin/ps".into(), self.services.clone());
        let table = ps.command(["-axo", "pid=,rss=,time=,command="], TIMEOUT);
        let table = ps.require(ps.run(&table, cancel).await?, "reading the processes of the VMs")?;
        let processes = parse_processes(&table.stdout);
        let clients = clients(&processes, &sizes.keys().map(InstanceId::as_str).collect());
        let hosts = self.hosts(&clients, &processes, cancel).await?;
        // One after the other: there are few, and each has five seconds at most.
        let mut memory = BTreeMap::new();
        for id in sizes.keys().filter(|id| clients.contains_key(id.as_str())) {
            memory.insert(id.clone(), guest_memory_mb(&tart, id, cancel).await?);
        }
        let now = Instant::now();
        let mut counters = self.cpu.lock().unwrap_or_else(PoisonError::into_inner);
        let before = std::mem::take(&mut *counters);
        let shapes = self.sizes.lock().unwrap_or_else(PoisonError::into_inner).clone();
        let mut usage = BTreeMap::new();
        for (id, disk_used_gb) in sizes {
            // An older macOS runs the VM in `tart run` itself.
            let Some(process) = hosts.get(id.as_str()).or_else(|| clients.get(id.as_str())) else {
                continue;
            };
            let size = shapes.get(&id).copied().unwrap_or_else(|| self.size());
            let limit = i64::from(size.memory_gb) * 1024;
            let sample = (process.cpu_seconds, now);
            let used = memory.remove(&id).flatten().unwrap_or(process.memory_kb / 1024);
            let measured = ResourceUsage {
                cpu_percent: before.get(&id).and_then(|before| percent(*before, sample, size.cpus)),
                // The process has more than the VM.
                memory_used_mb: Some(used.min(limit)),
                memory_limit_mb: Some(limit),
                disk_used_gb,
            };
            counters.insert(id.clone(), sample);
            usage.insert(id, measured);
        }
        Ok(usage)
    }

    /// The process that has each VM of `clients`. It names no VM, but it holds its disk open.
    async fn hosts<'a>(
        &self,
        clients: &BTreeMap<&'a str, &'a Process>,
        processes: &'a [Process],
        cancel: &CancellationToken,
    ) -> Result<BTreeMap<&'a str, &'a Process>, RuntimeError> {
        let home = self.home();
        let disks: BTreeMap<_, _> = clients.keys().map(|name| (disk(&home, name), *name)).collect();
        if disks.is_empty() {
            return Ok(BTreeMap::new());
        }
        let lsof = Tool::new("/usr/sbin/lsof".into(), self.services.clone());
        let arguments = ["-Fpn", "--"].into_iter().chain(disks.keys().map(String::as_str));
        // It fails when nobody has one of the disks, and still lists the others.
        match lsof.run(&lsof.command(arguments, TIMEOUT), cancel).await {
            Ok(holders) => Ok(parse_holders(&holders.stdout, &disks, processes)),
            Err(RuntimeError::Cancelled) => Err(RuntimeError::Cancelled),
            // The numbers of `tart run` are better than none.
            Err(_) => Ok(BTreeMap::new()),
        }
    }
}

/// The memory that the VM itself uses: its process always has all of it. `None` when the VM does not say.
async fn guest_memory_mb(
    tart: &Tool,
    id: &InstanceId,
    cancel: &CancellationToken,
) -> Result<Option<i64>, RuntimeError> {
    let ask = Command {
        output_limit: Some(GUEST_OUTPUT),
        ..tart.command(["exec", id.as_str(), "bash", "-c", GUEST_MEMORY], GUEST_TIMEOUT)
    };
    match tart.run(&ask, cancel).await {
        Err(RuntimeError::Cancelled) => Err(RuntimeError::Cancelled),
        Ok(answer) if answer.succeeded() => Ok(parse_guest_memory(&answer.stdout)),
        _ => Ok(None),
    }
}

/// The CPU used between two samples, as a percentage of the CPUs of the VM. `None` when the counter started again, and when
/// no time went by.
fn percent(before: (f64, Instant), now: (f64, Instant), cpus: u32) -> Option<f64> {
    let used = now.0 - before.0;
    let passed = now.1.saturating_duration_since(before.1).as_secs_f64();
    let percent = used / passed * 100.0 / f64::from(cpus.max(1));
    (used >= 0.0 && passed > 0.0).then(|| percent.min(100.0))
}

fn disk(home: &Path, name: &str) -> String {
    format!("{}/vms/{name}/disk.img", home.display())
}

fn parse_processes(text: &str) -> Vec<Process> {
    let field = |rest: &mut &str| {
        let (field, after) = rest.trim_start().split_once(' ')?;
        *rest = after;
        Some(field.to_owned())
    };
    let process = |mut line: &str| {
        Some(Process {
            pid: field(&mut line)?.parse().ok()?,
            memory_kb: field(&mut line)?.parse().ok()?,
            cpu_seconds: cpu_seconds(&field(&mut line)?)?,
            command: line.trim().to_owned(),
        })
    };
    text.lines().filter_map(process).collect()
}

/// The CPU time of `ps`: `M:SS.ss`, `H:MM:SS.ss` or `D-HH:MM:SS`.
fn cpu_seconds(text: &str) -> Option<f64> {
    let (days, clock) = text.split_once('-').unwrap_or(("0", text));
    let mut seconds = 0.0;
    for part in clock.split(':') {
        seconds = seconds * 60.0 + part.parse::<f64>().ok()?;
    }
    Some(days.parse::<f64>().ok()? * 86_400.0 + seconds)
}

/// The `tart run … <name>` of each VM in `names`.
fn clients<'a>(processes: &'a [Process], names: &BTreeSet<&str>) -> BTreeMap<&'a str, &'a Process> {
    let client = |process: &'a Process| {
        let mut words = process.command.split_whitespace();
        let (program, verb, name) = (words.next()?, words.next()?, words.next_back()?);
        let is_tart = program == "tart" || program.ends_with("/tart");
        (is_tart && verb == "run" && names.contains(name)).then_some((name, process))
    };
    processes.iter().filter_map(client).collect()
}

/// Which process of macOS has which of the `disks`, from what `lsof -Fpn` says: a line with `p` and a number, and then
/// lines with `n` and what that process has open.
fn parse_holders<'a>(
    text: &str,
    disks: &BTreeMap<String, &'a str>,
    processes: &'a [Process],
) -> BTreeMap<&'a str, &'a Process> {
    let mut holder = None;
    let mut found = BTreeMap::new();
    for line in text.lines() {
        if let Some(pid) = line.strip_prefix('p') {
            let pid = pid.parse::<u32>().ok();
            let mut hosts = processes.iter().filter(|process| process.command.contains(VM_PROCESS));
            holder = hosts.find(|process| Some(process.pid) == pid);
        } else if let Some(name) = line.strip_prefix('n').and_then(|path| disks.get(path)) {
            found.extend(holder.map(|holder| (*name, holder)));
        }
    }
    found
}

/// What Activity Monitor calls used, without what macOS only keeps in case it is needed. `None` for numbers that no Mac has: the
/// VM wrote them.
fn parse_guest_memory(text: &str) -> Option<i64> {
    let mut lines = text.lines();
    let page = lines.next()?.trim().parse::<i64>().ok().filter(|page| *page > 0)?;
    let mut pages = None;
    for line in lines {
        let Some((kind, count)) = line.split_once(':') else {
            continue;
        };
        if ["Pages active", "Pages wired down", "Pages occupied by compressor"].contains(&kind) {
            let count = count.trim().trim_end_matches('.').parse::<i64>().ok();
            pages = Some(pages.unwrap_or(0_i64).checked_add(count.filter(|count| *count >= 0)?)?);
        }
    }
    pages?.checked_mul(page).map(|bytes| bytes / MEBIBYTE)
}

#[cfg(test)]
mod tests {
    use super::*;

    // TartProcessSamplesTests
    #[test]
    fn the_processes_are_read() {
        let table = "  101  2048   1:30.50 /opt/homebrew/bin/tart run --no-graphics kinhin-a\n\
                     102 4194304 01:02:03.00 /System/x/com.apple.Virtualization.VirtualMachine.xpc/y z\n\
                     x 1 0:01 broken\n103 x 0:01 broken\n104 1 x broken\n105 1\n107\n108 1 0:01\n106 1 0:01 tart\n";
        let processes = parse_processes(table);
        let numbers: Vec<_> = processes.iter().map(|one| (one.pid, one.memory_kb)).collect();
        assert_eq!(numbers, [(101, 2048), (102, 4_194_304), (106, 1)]);
        let found = clients(&processes, &BTreeSet::from(["kinhin-a", "tart"]));
        assert_eq!(found.keys().collect::<Vec<_>>(), [&"kinhin-a"]);
        let disks = BTreeMap::from([("/d/a".to_owned(), "kinhin-a")]);
        let holders = parse_holders("p101\nn/d/a\np102\nn/other\nn/d/a\nf5\npx\nn/d/a\n", &disks, &processes);
        assert_eq!(holders["kinhin-a"].pid, 102);
        assert!(parse_holders("p101\nn/d/a\n", &disks, &processes).is_empty());
    }

    #[test]
    fn only_a_run_of_tart_with_the_name_at_its_end_is_a_client() {
        for (command, is_client) in [
            ("", false),
            ("tart", false),
            ("tart run", false),
            ("other run a", false),
            ("/x/tart exec a", false),
            ("/x/tart run b", false),
            ("tart run --x a", true),
        ] {
            let processes = parse_processes(&format!("1 1 0:01 {command}"));
            assert_eq!(
                clients(&processes, &BTreeSet::from(["a"])).len() == 1,
                is_client,
                "{command}"
            );
        }
    }

    #[test]
    fn a_cpu_time_is_read_in_each_of_its_forms() {
        for (text, seconds) in [
            ("1:30.50", Some(90.5)),
            ("1:00:01.00", Some(3601.0)),
            ("2-01:00:00", Some(176_400.0)),
            ("x-01:00", None),
            ("1:x", None),
            ("", None),
        ] {
            assert_eq!(cpu_seconds(text), seconds, "{text}");
        }
    }

    // TartGuestMemoryTests
    #[test]
    fn the_memory_of_a_guest_is_only_taken_when_a_mac_could_have_it() {
        let huge = i64::MAX;
        for (text, expected) in [
            (
                "16384\nMach Virtual Memory Statistics: (page size of 16384 bytes)\nPages free: 5.\nPages active: \
              64.\nPages wired down: 64.\nPages occupied by compressor: 64.\nbye\n"
                    .to_owned(),
                Some(3),
            ),
            (String::new(), None),
            ("x\nPages active: 1.".to_owned(), None),
            ("0\nPages active: 1.".to_owned(), None),
            ("4096\nPages free: 1.".to_owned(), None),
            ("4096\nPages active: x.".to_owned(), None),
            ("4096\nPages active: -5.".to_owned(), None),
            (format!("4096\nPages active: {huge}.\nPages wired down: 1."), None),
            (format!("4096\nPages active: {huge}."), None),
        ] {
            assert_eq!(parse_guest_memory(&text), expected, "{text}");
        }
    }

    #[test]
    fn the_percentage_is_that_of_the_cpus_of_the_vm() {
        let start = Instant::now();
        let later = start + Duration::from_secs(10);
        assert_eq!(percent((5.0, start), (25.0, later), 4), Some(50.0));
        assert_eq!(percent((5.0, start), (105.0, later), 4), Some(100.0));
        assert_eq!(percent((5.0, start), (4.0, later), 4), None);
        assert_eq!(percent((5.0, start), (6.0, start), 4), None);
    }
}
