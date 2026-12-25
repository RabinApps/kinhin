//! A report for a terminal. `BenchmarkReportText.swift`.

use kinhin_domain::Timestamp;
use kinhin_domain::bench::{
    BenchmarkOutcome as Outcome, BenchmarkProgress, BenchmarkReport, BenchmarkStep, BenchmarkSuiteResult,
    ToolchainBenchRow,
};

const MS_PER_SECOND: f64 = 1000.0;
const SECONDS_PER_MINUTE: f64 = 60.0;
const SECONDS_PER_HOUR: f64 = 3600.0;
/// How wide a time is in the table of toolchains.
const CELL: usize = 10;

/// `812 ms`, `12.4 s`, `3 m 12 s` or `1 h 04 m`.
#[must_use]
pub fn duration(milliseconds: f64) -> String {
    let seconds = milliseconds / MS_PER_SECOND;
    let whole = seconds.round();
    let (minutes, hours) = ((whole / SECONDS_PER_MINUTE).floor(), (whole / SECONDS_PER_HOUR).floor());
    if milliseconds < MS_PER_SECOND {
        format!("{milliseconds:.0} ms")
    } else if seconds < SECONDS_PER_MINUTE {
        format!("{seconds:.1} s")
    } else if whole < SECONDS_PER_HOUR {
        format!("{minutes:.0} m {:02.0} s", whole % SECONDS_PER_MINUTE)
    } else {
        let minutes = (whole % SECONDS_PER_HOUR / SECONDS_PER_MINUTE).floor();
        format!("{hours:.0} h {minutes:02.0} m")
    }
}

/// `245 MB/s`, with 1000 bytes in a KB as on the label of a disk.
#[must_use]
pub fn throughput(bytes_per_second: f64) -> String {
    for (unit, size) in [("GB/s", 1e9), ("MB/s", 1e6), ("KB/s", 1e3)] {
        let amount = bytes_per_second / size;
        if amount >= 100.0 {
            return format!("{amount:.0} {unit}");
        } else if amount >= 1.0 {
            return format!("{amount:.1} {unit}");
        }
    }
    format!("{bytes_per_second:.0} B/s")
}

/// What a run does, in one short line: `boot › docker › exec-ready`.
#[must_use]
pub fn progress_line(progress: &BenchmarkProgress) -> String {
    let phase = Some(&progress.phase).filter(|phase| *phase != super::progress::RUNNING);
    let parts = [
        phase,
        progress.suite.as_ref(),
        progress.runtime.as_ref(),
        progress.step.as_ref(),
    ];
    let parts: Vec<&str> = parts.into_iter().flatten().map(String::as_str).collect();
    parts.join(" › ")
}

/// Whether something failed that should have worked. What was skipped did not.
#[must_use]
pub fn has_failures(report: &BenchmarkReport) -> bool {
    report.suites.iter().any(|suite| {
        let mut rows = suite.toolchains.iter().flatten();
        suite.status == Outcome::Failed || rows.any(|row| row.status == Outcome::Failed)
    })
}

/// All of `report`, with a block for each suite.
#[must_use]
pub fn summary(report: &BenchmarkReport) -> String {
    let host = &report.host;
    let seconds = |date: Timestamp| date.unix_seconds();
    let took = seconds(report.finished_at.timestamp()) - seconds(report.started_at.timestamp());
    let mut lines = vec![
        format!(
            "benchmark {} — {}, {} cores, {} GB, {}",
            report.run_id, host.chip, host.cores, host.memory_gb, report.intensity
        ),
        format!(
            "took {} · kinhin {}",
            duration(took * MS_PER_SECOND),
            report.kinhin_version
        ),
    ];
    for suite in &report.suites {
        lines.extend([String::new(), heading(suite)]);
        match &suite.status {
            Outcome::Skipped => lines.push(format!("  skipped: {}", or_nothing(suite.skip_reason.as_ref()))),
            Outcome::Failed => {
                lines.push(format!("  failed: {}", or_nothing(suite.error.as_ref())));
                lines.extend(steps(&suite.steps));
            }
            Outcome::Ran | Outcome::Unknown(_) => {
                lines.extend(steps(&suite.steps));
                lines.extend(suite.toolchains.iter().flat_map(|rows| toolchains(rows)));
            }
        }
    }
    lines.join("\n")
}

fn or_nothing(text: Option<&String>) -> &str {
    text.map_or("", String::as_str)
}

fn heading(suite: &BenchmarkSuiteResult) -> String {
    let name = format!("{} › {}", suite.name, suite.runtime);
    let platform = suite.platform.iter().map(|platform| format!("({platform})"));
    let notes = suite.notes.iter().map(|note| format!("[{note}]"));
    let parts: Vec<String> = [name].into_iter().chain(platform).chain(notes).collect();
    parts.join(" ")
}

/// The width of a column with `names`.
fn width<'a>(names: impl Iterator<Item = &'a String>) -> usize {
    names.map(|name| name.chars().count()).max().unwrap_or_default() + 2
}

fn steps(steps: &[BenchmarkStep]) -> Vec<String> {
    let width = width(steps.iter().map(|step| &step.name));
    let line = |step: &BenchmarkStep| format!("  {:width$}{}", step.name, detail(step));
    steps.iter().map(line).collect()
}

fn detail(step: &BenchmarkStep) -> String {
    if step.skipped == Some(true) {
        return format!("skipped — {}", or_nothing(step.note.as_ref()));
    }
    let mut parts = vec![duration(step.duration_ms)];
    let samples = step.samples.unwrap_or(1);
    if let (Some(min), Some(max)) = (step.min_ms, step.max_ms)
        && samples > 1
    {
        let (min, max) = (duration(min), duration(max));
        parts.push(format!("(min {min}, max {max}, n={samples})"));
    }
    parts.extend(step.throughput.map(throughput));
    parts.extend(step.note.iter().map(|note| format!("— {note}")));
    parts.join("  ")
}

fn toolchains(rows: &[ToolchainBenchRow]) -> Vec<String> {
    let width = width(rows.iter().map(|row| &row.tool));
    let head = format!("  {:width$}INSTALL     VERIFY      WORKLOAD    STATUS", "TOOL");
    let cell = |time: Option<f64>| format!("{:CELL$}", time.map_or_else(|| "—".to_owned(), duration));
    let line = |row: &ToolchainBenchRow| {
        let times = [row.install_ms, row.verify_ms, row.workload_ms].map(cell).join("  ");
        format!("  {:width$}{times}  {}", row.tool, status(row))
    };
    [head].into_iter().chain(rows.iter().map(line)).collect()
}

fn status(row: &ToolchainBenchRow) -> String {
    match (&row.status, &row.note, &row.skip_reason) {
        (Outcome::Skipped, _, reason) => format!("skipped — {}", or_nothing(reason.as_ref())),
        (Outcome::Failed, note, _) => format!("failed — {}", or_nothing(note.as_ref())),
        (Outcome::Ran | Outcome::Unknown(_), Some(note), _) => note.clone(),
        (Outcome::Ran | Outcome::Unknown(_), None, Some(reason)) => format!("verify only — {reason}"),
        (Outcome::Ran | Outcome::Unknown(_), None, None) => "ok".to_owned(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::bench::samples::{report, row, suite};

    // BenchmarkReportTests: the formats.
    #[test]
    fn times_and_speeds_read_well() {
        for (milliseconds, expected) in [
            (0.0, "0 ms"),
            (812.4, "812 ms"),
            (12_440.0, "12.4 s"),
            (192_000.0, "3 m 12 s"),
            (61_400.0, "1 m 01 s"),
            (3_840_000.0, "1 h 04 m"),
        ] {
            assert_eq!(duration(milliseconds), expected);
        }
        for (speed, expected) in [
            (12.0, "12 B/s"),
            (1_500.0, "1.5 KB/s"),
            (245e6, "245 MB/s"),
            (2.34e9, "2.3 GB/s"),
        ] {
            assert_eq!(throughput(speed), expected);
        }
    }

    #[test]
    fn a_line_says_where_a_run_is() {
        let mut progress = BenchmarkProgress {
            completed: Vec::new(),
            phase: "preflight".to_owned(),
            runtime: None,
            step: None,
            suite: None,
        };
        assert_eq!(progress_line(&progress), "preflight");
        progress.phase = "running".to_owned();
        progress.suite = Some("boot".to_owned());
        progress.runtime = Some("docker".to_owned());
        progress.step = Some("exec-ready".to_owned());
        assert_eq!(progress_line(&progress), "boot › docker › exec-ready");
    }

    #[test]
    fn a_report_has_a_block_for_each_suite() {
        let timed = BenchmarkStep {
            max_ms: Some(1_200.0),
            min_ms: Some(800.0),
            samples: Some(3),
            note: Some("create + start".to_owned()),
            throughput: Some(1e6),
            ..super::super::context::step("start", 1_000.0)
        };
        let left_out = BenchmarkStep {
            skipped: Some(true),
            note: Some("no Swift".to_owned()),
            ..super::super::context::step("swift-build", 0.0)
        };
        let mut boot = suite("boot", Outcome::Ran);
        boot.platform = Some("linux/arm64".to_owned());
        boot.notes = vec!["emulated".to_owned()];
        boot.steps = vec![timed, left_out];
        let mut casual = suite("casual", Outcome::Failed);
        casual.error = Some("broke".to_owned());
        casual.steps = vec![super::super::context::step("untar", 20.0)];
        let mut xcode = suite("xcode", Outcome::Skipped);
        xcode.skip_reason = Some("needs a Mac".to_owned());
        let mut tools = suite("toolchains", Outcome::Ran);
        tools.toolchains = Some(vec![
            ToolchainBenchRow {
                install_ms: Some(1_500.0),
                verify_ms: Some(30.0),
                ..row("node", Outcome::Ran)
            },
            ToolchainBenchRow {
                skip_reason: Some("offline".to_owned()),
                ..row("gh", Outcome::Ran)
            },
            ToolchainBenchRow {
                note: Some("preinstalled".to_owned()),
                ..row("jq", Outcome::Ran)
            },
            ToolchainBenchRow {
                skip_reason: Some("not there".to_owned()),
                ..row("go", Outcome::Skipped)
            },
            ToolchainBenchRow {
                note: Some("no".to_owned()),
                ..row("rust", Outcome::Failed)
            },
        ]);
        let report = report(vec![boot, casual, xcode, tools]);
        let expected = [
            "benchmark bench-20270115-090000-a3f1 — Chip, 8 cores, 16 GB, quick",
            "took 1 m 30 s · kinhin 1.2.3",
            "",
            "boot › docker (linux/arm64) [emulated]",
            "  start        1.0 s  (min 800 ms, max 1.2 s, n=3)  1.0 MB/s  — create + start",
            "  swift-build  skipped — no Swift",
            "",
            "casual › docker",
            "  failed: broke",
            "  untar  20 ms",
            "",
            "xcode › docker",
            "  skipped: needs a Mac",
            "",
            "toolchains › docker",
            "  TOOL  INSTALL     VERIFY      WORKLOAD    STATUS",
            "  node  1.5 s       30 ms       —           ok",
            "  gh    —           —           —           verify only — offline",
            "  jq    —           —           —           preinstalled",
            "  go    —           —           —           skipped — not there",
            "  rust  —           —           —           failed — no",
        ];
        assert_eq!(summary(&report), expected.join("\n"));
        assert!(has_failures(&report));
        let skipped = suite("boot", Outcome::Skipped);
        assert!(!has_failures(&super::super::samples::report(vec![skipped])));
        let mut only_a_row = suite("toolchains", Outcome::Ran);
        only_a_row.toolchains = Some(vec![row("rust", Outcome::Failed)]);
        assert!(has_failures(&super::super::samples::report(vec![only_a_row])));
    }
}
