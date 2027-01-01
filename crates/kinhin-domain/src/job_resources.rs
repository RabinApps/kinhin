//! The CPUs and memory a job asks for in its labels (`job_resources:`). `JobResources.swift`.

use serde::{Deserialize, Serialize};

use crate::ForgeJob;

/// The largest number a label may hold: more is a typo, and far from overflowing any sum.
const LARGEST: i64 = 100_000;
/// How much of a misspelled label a message shows.
const SHOWN_CHARACTERS: usize = 80;

/// The CPUs and memory a job asks for with labels such as `kinhin-cpu-8` and `kinhin-memory-16gb`. For what it leaves out
/// its instance gets the configured size.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord, Serialize, Deserialize)]
pub struct JobResources {
    /// The CPUs.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub cpus: Option<i64>,
    /// The memory in GB.
    #[serde(rename = "memoryGB", skip_serializing_if = "Option::is_none")]
    pub memory_gb: Option<i64>,
}

/// What the size labels of a job come to.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum SizeRequest {
    /// It asks for this.
    Valid(JobResources),
    /// Its labels are no size, for this reason.
    Invalid(String),
}

impl SizeRequest {
    /// The size, if the labels are one.
    #[must_use]
    pub const fn asked(&self) -> Option<JobResources> {
        match self {
            Self::Valid(resources) => Some(*resources),
            Self::Invalid(_) => None,
        }
    }
}

#[derive(Clone, Copy, PartialEq, Eq)]
enum Kind {
    Cpu,
    Memory,
}

impl Kind {
    const fn key(self) -> &'static str {
        match self {
            Self::Cpu => "kinhin-cpu",
            Self::Memory => "kinhin-memory",
        }
    }

    /// The label that asks for `value` of this.
    fn label(self, value: i64) -> String {
        match self {
            Self::Cpu => format!("{}-{value}", self.key()),
            Self::Memory => format!("{}-{value}gb", self.key()),
        }
    }

    /// How such a label is written.
    const fn example(self) -> &'static str {
        match self {
            Self::Cpu => "kinhin-cpu-4",
            Self::Memory => "kinhin-memory-8gb",
        }
    }

    /// The number in `text`, which is the end of a label.
    fn value(self, text: &str) -> Option<i64> {
        let digits = match self {
            Self::Cpu => text,
            Self::Memory => text.strip_suffix("gb")?,
        };
        let is_number = !digits.starts_with('0') && digits.bytes().all(|byte| byte.is_ascii_digit());
        let value = digits.parse().ok().filter(|_| is_number);
        value.filter(|value| *value <= LARGEST)
    }
}

/// The kind of a size label and what comes after it, however the forge spells it: Bitbucket has `kinhin.cpu.8`, Azure
/// Pipelines `kinhin_cpu_8` and Buildkite `kinhin-cpu=8`.
fn parts(label: &str) -> Option<(Kind, &str)> {
    let is_separator = |c: char| ['-', '.', '_', '='].contains(&c);
    [Kind::Cpu, Kind::Memory].into_iter().find_map(|kind| {
        let (head, rest) = label.split_at_checked(kind.key().len())?;
        if head.to_ascii_lowercase().replace(is_separator, "-") != kind.key() {
            return None;
        }
        let text = if rest.is_empty() {
            Some("")
        } else {
            rest.strip_prefix(is_separator)
        };
        text.map(|text| (kind, text))
    })
}

impl JobResources {
    /// The labels that ask for exactly this. The runner of the instance registers with them.
    #[must_use]
    pub fn labels(&self) -> Vec<String> {
        let cpus = self.cpus.map(|cpus| Kind::Cpu.label(cpus));
        let memory = self.memory_gb.map(|memory_gb| Kind::Memory.label(memory_gb));
        cpus.into_iter().chain(memory).collect()
    }

    /// What it asks for, in words: `8 CPUs and 16 GB of memory`.
    #[must_use]
    pub fn summary(&self) -> String {
        let cpus = self
            .cpus
            .map(|cpus| format!("{cpus} CPU{}", if cpus == 1 { "" } else { "s" }));
        let memory = self.memory_gb.map(|memory_gb| format!("{memory_gb} GB of memory"));
        cpus.into_iter().chain(memory).collect::<Vec<_>>().join(" and ")
    }

    /// Takes the size labels out of `labels`: the request they make, if there are any, and the other labels.
    #[must_use]
    pub fn read(labels: &[String]) -> (Option<SizeRequest>, Vec<String>) {
        let mut asked = Self::default();
        let mut problem = None;
        let mut others = Vec::new();
        for label in labels {
            let Some((kind, text)) = parts(label) else {
                others.push(label.clone());
                continue;
            };
            // Runners register the lowercase spelling, and some forges compare labels exactly.
            let is_lowercase = !label.bytes().any(|byte| byte.is_ascii_uppercase());
            let Some(value) = kind.value(text).filter(|_| is_lowercase) else {
                problem.get_or_insert_with(|| {
                    let shown: String = label.chars().take(SHOWN_CHARACTERS).collect();
                    format!("'{shown}' is not a size: write it like {}", kind.example())
                });
                continue;
            };
            let slot = match kind {
                Kind::Cpu => &mut asked.cpus,
                Kind::Memory => &mut asked.memory_gb,
            };
            if let Some(earlier) = slot.replace(value).filter(|earlier| *earlier != value) {
                let (one, other) = (kind.label(earlier), kind.label(value));
                problem.get_or_insert_with(|| format!("it asks for both {one} and {other}"));
            }
        }
        if others.len() == labels.len() {
            return (None, others);
        }
        (
            Some(problem.map_or(SizeRequest::Valid(asked), SizeRequest::Invalid)),
            others,
        )
    }

    /// Every label a fleet with these limits serves, which a forge that lists only matching jobs (Forgejo) is asked about:
    /// each value up to 64, then steps of 8.
    #[must_use]
    pub fn served_labels(max_cpus: i64, max_memory_gb: i64) -> Vec<String> {
        let up_to = |limit: i64, kind: Kind| {
            let values = (1..=limit.min(1024)).filter(|value| *value <= 64 || value % 8 == 0);
            values.map(move |value| kind.label(value))
        };
        up_to(max_cpus, Kind::Cpu)
            .chain(up_to(max_memory_gb, Kind::Memory))
            .collect()
    }

    /// Whether a fleet that registers `served` reads size labels. A job with one it does not serve is then still its own
    /// to report.
    #[must_use]
    pub fn are_served(served: &[String]) -> bool {
        served.iter().any(|label| *label == Kind::Cpu.label(1))
    }
}

/// Whether `label` asks for a size, also when it is misspelled.
#[must_use]
pub fn is_size_label(label: &str) -> bool {
    parts(label).is_some()
}

/// A size label as `key=value`, the form that a Buildkite agent query rule asks for; `None` for every other label.
#[must_use]
pub fn size_tag(label: &str) -> Option<String> {
    parts(label).map(|(kind, text)| format!("{}={text}", kind.key()))
}

impl ForgeJob {
    /// Reads the size labels into `resources`, so that routing, images and placement see the job without them. A job that a
    /// runner has already keeps its labels.
    pub fn read_resources(&mut self) {
        let labels = self.labels.as_deref().unwrap_or_default();
        if self.is_assigned || !labels.iter().any(|label| is_size_label(label)) {
            return;
        }
        let (request, others) = JobResources::read(labels);
        self.resources = request;
        self.labels = Some(others);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn owned(labels: &[&str]) -> Vec<String> {
        labels.iter().map(|label| (*label).to_owned()).collect()
    }

    fn read(labels: &[&str]) -> Option<SizeRequest> {
        JobResources::read(&owned(labels)).0
    }

    fn size(cpus: Option<i64>, memory_gb: Option<i64>) -> JobResources {
        JobResources { cpus, memory_gb }
    }

    // JobResourcesTests
    #[test]
    fn a_size_is_read_in_the_spelling_of_every_forge() {
        for (labels, cpus, memory_gb) in [
            (&["kinhin-cpu-8", "kinhin-memory-16gb"][..], Some(8), Some(16)),
            (&["kinhin.cpu.8", "kinhin.memory.16gb"], Some(8), Some(16)),
            (&["kinhin_cpu_8"], Some(8), None),
            (&["kinhin-cpu=8", "kinhin-memory=16gb"], Some(8), Some(16)),
            (&["kinhin-memory-16gb"], None, Some(16)),
            // Azure Pipelines has a demand and the label that is made from it.
            (&["kinhin_cpu_8", "kinhin-cpu-8"], Some(8), None),
            (&["kinhin-cpu-100000"], Some(100_000), None),
        ] {
            let expected = Some(SizeRequest::Valid(size(cpus, memory_gb)));
            assert_eq!(read(labels), expected, "{labels:?}");
        }
    }

    #[test]
    fn the_other_labels_stay_in_their_order() {
        let labels = owned(&["linux", "kinhin-cpu-2", "x64", "kinhin-cpus-2", "kinhin", "kinhin-cp"]);
        let (request, others) = JobResources::read(&labels);
        assert_eq!(request.and_then(|request| request.asked()), Some(size(Some(2), None)));
        assert_eq!(others, owned(&["linux", "x64", "kinhin-cpus-2", "kinhin", "kinhin-cp"]));
        assert_eq!(JobResources::read(&others), (None, others.clone()));
    }

    #[test]
    fn what_is_no_size_says_how_to_write_one() {
        for (label, example) in [
            ("kinhin-cpu", "kinhin-cpu-4"),
            ("kinhin-cpu-", "kinhin-cpu-4"),
            ("kinhin-cpu-0", "kinhin-cpu-4"),
            ("kinhin-cpu-08", "kinhin-cpu-4"),
            ("kinhin-cpu-+8", "kinhin-cpu-4"),
            ("kinhin-cpu--8", "kinhin-cpu-4"),
            ("kinhin-cpu-1.5", "kinhin-cpu-4"),
            ("kinhin-cpu-٨", "kinhin-cpu-4"),
            ("kinhin-cpu-100001", "kinhin-cpu-4"),
            ("kinhin-cpu-99999999999999999999", "kinhin-cpu-4"),
            ("Kinhin-CPU-8", "kinhin-cpu-4"),
            ("kinhin-memory-16", "kinhin-memory-8gb"),
            ("kinhin-memory-16GB", "kinhin-memory-8gb"),
            ("kinhin-memory-gb", "kinhin-memory-8gb"),
            ("kinhin-memory-16mb", "kinhin-memory-8gb"),
        ] {
            let expected = SizeRequest::Invalid(format!("'{label}' is not a size: write it like {example}"));
            assert_eq!(expected.asked(), None);
            assert_eq!(read(&[label]), Some(expected));
        }
        let long = format!("kinhin-cpu-{}", "9".repeat(200));
        let expected = format!("'{}' is not a size: write it like kinhin-cpu-4", &long[..80]);
        assert_eq!(read(&[&long]), Some(SizeRequest::Invalid(expected)));
    }

    #[test]
    fn two_sizes_of_one_kind_are_refused_and_the_first_problem_is_told() {
        let both = "it asks for both kinhin-memory-4gb and kinhin-memory-8gb".to_owned();
        let labels = ["kinhin-memory-4gb", "kinhin-memory-8gb", "kinhin-cpu-x"];
        assert_eq!(read(&labels), Some(SizeRequest::Invalid(both)));
        let twice = ["kinhin-cpu-2", "kinhin-cpu-2"];
        assert_eq!(read(&twice), Some(SizeRequest::Valid(size(Some(2), None))));
        let odd = "'kinhin-cpu-x' is not a size: write it like kinhin-cpu-4".to_owned();
        let labels = ["kinhin-cpu-x", "kinhin-cpu-1", "kinhin-cpu-2"];
        assert_eq!(read(&labels), Some(SizeRequest::Invalid(odd)));
    }

    #[test]
    fn a_label_of_many_bytes_is_no_size() {
        for label in ["kinhin-cpé-8", "ééééééééé", "", "kinhin-cp🦀"] {
            assert!(!is_size_label(label), "{label}");
        }
    }

    #[test]
    fn a_runner_registers_with_the_labels_of_its_size() {
        assert_eq!(size(Some(8), Some(16)).labels(), ["kinhin-cpu-8", "kinhin-memory-16gb"]);
        assert_eq!(size(None, Some(1)).labels(), ["kinhin-memory-1gb"]);
        assert_eq!(size_tag("kinhin-memory-16gb").as_deref(), Some("kinhin-memory=16gb"));
        assert_eq!(size_tag("kinhin-docker"), None);
    }

    #[test]
    fn a_size_reads_as_words() {
        for (cpus, memory_gb, expected) in [
            (Some(8), Some(16), "8 CPUs and 16 GB of memory"),
            (Some(1), None, "1 CPU"),
            (None, Some(2), "2 GB of memory"),
        ] {
            assert_eq!(size(cpus, memory_gb).summary(), expected);
        }
    }

    #[test]
    fn a_forge_is_asked_about_every_size_there_can_be() {
        assert_eq!(
            JobResources::served_labels(2, 1),
            ["kinhin-cpu-1", "kinhin-cpu-2", "kinhin-memory-1gb"]
        );
        let large = JobResources::served_labels(0, 5000);
        assert_eq!(large.len(), 64 + 120);
        assert_eq!(large.last().unwrap(), "kinhin-memory-1024gb");
        assert!(JobResources::are_served(&JobResources::served_labels(1, 0)));
        assert!(!JobResources::are_served(&large));
    }

    #[test]
    fn a_job_loses_its_size_labels_once_they_are_read() {
        let labels = owned(&["linux", "kinhin-cpu-2"]);
        let queued = ForgeJob {
            labels: Some(labels.clone()),
            ..ForgeJob::new("build")
        };
        let mut job = queued.clone();
        job.read_resources();
        assert_eq!(job.resources, Some(SizeRequest::Valid(size(Some(2), None))));
        assert_eq!(job.labels, Some(owned(&["linux"])));

        let assigned = ForgeJob {
            is_assigned: true,
            ..queued
        };
        for unread in [assigned, ForgeJob::new("build")] {
            let mut job = unread.clone();
            job.read_resources();
            assert_eq!(job, unread);
        }
    }

    #[test]
    fn a_record_leaves_out_what_was_not_asked() {
        let text = serde_json::to_string(&size(Some(2), None)).unwrap();
        assert_eq!(text, r#"{"cpus":2}"#);
        let both: JobResources = serde_json::from_str(r#"{"cpus":2,"memoryGB":4}"#).unwrap();
        assert_eq!(both, size(Some(2), Some(4)));
    }
}
