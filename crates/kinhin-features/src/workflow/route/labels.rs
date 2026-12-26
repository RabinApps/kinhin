//! Which labels a job asks for once it is routed. `WorkflowRouteEditor.editJobLabels`.

use kinhin_domain::RuntimeId;

use crate::video::music::quoted;

/// What a job asks for that wants an Apple container.
const APPLE: &str = "kinhin-container";
/// Before the name of one pool of them.
const APPLE_POOL: &str = "kinhin-container-";
/// Those of the other runtimes.
const DOCKER: &str = "kinhin-docker";
const HYPERV: &str = "kinhin-hyperv";
const HOST: &str = "kinhin-host";
/// What YAML reads as something else than text.
const RESERVED: [&str; 9] = ["true", "false", "yes", "no", "on", "off", "null", "y", "n"];

/// The runners that a job can be sent to: one pool of a runtime.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Offer {
    /// The labels that say what the pool is. A job that asks for nothing it has gets these.
    pub labels: Vec<String>,
    /// All labels that its runners register with.
    pub registered: Vec<String>,
}

impl Offer {
    fn has(&self, label: &str) -> bool {
        has(&self.registered, label)
    }
}

/// The label that sends a job to `runtime`. Tart has none: only a route or the default leads to its VMs.
#[must_use]
pub const fn marker(runtime: RuntimeId) -> Option<&'static str> {
    match runtime {
        RuntimeId::AppleContainer => Some(APPLE),
        RuntimeId::Docker => Some(DOCKER),
        RuntimeId::HyperV => Some(HYPERV),
        RuntimeId::Host => Some(HOST),
        RuntimeId::Tart => None,
    }
}

/// The label that sends a job to the Apple container pool `name`.
#[must_use]
pub fn pool_marker(name: &str) -> String {
    format!("{APPLE_POOL}{name}")
}

/// What a job that asks for `current` has to ask for to run on `runtime`, whose pools are `offers`, the usual one first. With
/// `pool`, on that Apple container pool.
///
/// A forge gives a job only to a runner with every label it asks for. So what no runner of the pool has goes, such as
/// `ubuntu-latest`, and the label of the runtime is added. When nothing is left, the job asks for all that the usual pool is.
#[must_use]
pub fn relabel(current: &[String], runtime: RuntimeId, offers: &[Offer], pool: Option<&str>) -> Vec<String> {
    let kept = |offer: &Offer| -> Vec<String> {
        let kept = current.iter().filter(|label| offer.has(label));
        // Where the fleet has such a label itself, it would lead the job away from the VMs.
        let kept = kept.filter(|label| runtime != RuntimeId::Tart || !is_marker(label));
        kept.cloned().collect()
    };
    // Of several that fit alike the first one counts.
    let best = offers.iter().map(kept).rev().max_by_key(Vec::len).unwrap_or_default();
    if best.is_empty() {
        return offers.first().map(|offer| offer.labels.clone()).unwrap_or_default();
    }
    let markers = marker(runtime)
        .map(str::to_owned)
        .into_iter()
        .chain(pool.map(pool_marker));
    markers.fold(best, |mut labels, marker| {
        if !has(&labels, &marker) {
            labels.push(marker);
        }
        labels
    })
}

fn has(labels: &[String], label: &str) -> bool {
    labels.iter().any(|own| own.eq_ignore_ascii_case(label))
}

fn is_marker(label: &str) -> bool {
    let label = label.to_ascii_lowercase();
    [APPLE, DOCKER, HYPERV, HOST].contains(&label.as_str()) || label.starts_with(APPLE_POOL)
}

/// `labels` as a list on one line.
pub(super) fn flow(labels: &[String]) -> String {
    let labels: Vec<_> = labels.iter().map(|label| plain_or_quoted(label)).collect();
    format!("[{}]", labels.join(", "))
}

fn plain_or_quoted(label: &str) -> String {
    let is_special = |letter: char| ",[]#:'\"{}&*!|>%@`\\".contains(letter) || letter.is_whitespace();
    let means_more = |label: &str| {
        let label = label.to_ascii_lowercase();
        let is_number = label.parse::<f64>().is_ok() || label.starts_with("0x") || label.starts_with("0o");
        is_number || RESERVED.contains(&label.as_str()) || label.starts_with(['-', '?', '=', '~'])
    };
    let needs_quotes = label.is_empty()
        || label.contains(|letter: char| is_special(letter) || letter.is_control() || letter == '\u{feff}')
        || means_more(label);
    if needs_quotes { quoted(label) } else { label.to_owned() }
}

#[cfg(test)]
mod tests {
    use kinhin_domain::RuntimeId::{AppleContainer, Docker, Host, HyperV, Tart};

    use super::*;

    fn list(labels: &str) -> Vec<String> {
        labels.split_whitespace().map(str::to_owned).collect()
    }

    fn offer(labels: &str) -> Offer {
        Offer {
            labels: list(labels),
            registered: list(&format!("{labels} general")),
        }
    }

    /// `testDropsLabelsThePoolDoesNotAdvertise`, `testAppendsMarkerForMarkerRuntimes`,
    /// `testScalarBecomesThePoolLabels` and `testTartStripsKinhinMarkers`
    #[test]
    fn a_job_asks_for_what_the_runners_have() {
        for (current, runtime, pool, offered, expected) in [
            (
                "ubuntu-latest",
                Docker,
                None,
                &["self-hosted linux kinhin-docker"][..],
                "self-hosted linux kinhin-docker",
            ),
            (
                "Self-Hosted macos",
                Docker,
                None,
                &["self-hosted linux"],
                "Self-Hosted kinhin-docker",
            ),
            (
                "linux KINHIN-docker",
                Docker,
                None,
                &["linux kinhin-docker"],
                "linux KINHIN-docker",
            ),
            ("windows", HyperV, None, &["windows"], "windows kinhin-hyperv"),
            ("general", Host, None, &["self-hosted"], "general kinhin-host"),
            (
                "a",
                AppleContainer,
                Some("big"),
                &["a"],
                "a kinhin-container kinhin-container-big",
            ),
            // The pool that has the most of it, and among equals the usual one.
            (
                "a gpu",
                AppleContainer,
                None,
                &["a", "a gpu", "a gpu x"],
                "a gpu kinhin-container",
            ),
            ("a", AppleContainer, None, &["A", "a"], "a kinhin-container"),
            // Only what is a label of kinhin goes, not one that only looks like it.
            (
                "kinhin-mine kinhin-docker",
                Tart,
                None,
                &["kinhin-mine kinhin-docker"],
                "kinhin-mine",
            ),
            (
                "kinhin-container-big",
                Tart,
                None,
                &["mac kinhin-container-big"],
                "mac kinhin-container-big",
            ),
            ("a", Tart, None, &[], ""),
        ] {
            let offers: Vec<_> = offered.iter().map(|labels| offer(labels)).collect();
            assert_eq!(
                relabel(&list(current), runtime, &offers, pool),
                list(expected),
                "{current}"
            );
        }
    }

    /// `testQuotesLabelsWithFlowMetacharacters`
    #[test]
    fn a_label_is_text_for_every_reader() {
        for plain in ["self-hosted", "macos-15", "x64", "a.b_c/d", "é"] {
            assert_eq!(plain_or_quoted(plain), plain);
        }
        for quoted in [
            "", "a b", "a,b", "a:b", "#a", "-a", "?", "15", "1.10", "0x1f", "Yes", "~", "a\\",
        ] {
            let written = plain_or_quoted(quoted);
            assert!(written.starts_with('"') && written.ends_with('"'), "{written}");
        }
        assert_eq!(flow(&list("a on")), "[a, \"on\"]");
        assert_eq!(plain_or_quoted("a\nb\u{1b}"), "\"a\\nb\\u001b\"");
    }
}
