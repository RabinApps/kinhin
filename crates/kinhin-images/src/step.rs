//! What the bakes of all runtimes say about a step.

use std::time::Duration;

use kinhin_core::command::{TIMED_OUT, failure_excerpt};
use kinhin_domain::ShellResult;
use kinhin_runtimes::Services;

/// The most of a script's output that goes to the log.
const LOGGED_OUTPUT: usize = 400;

/// Why a step failed that could take `limit`. One that ran out of time says how to allow more: the tool says only that it
/// was cancelled.
pub(crate) fn failure(services: &Services, result: &ShellResult, limit: Duration) -> String {
    let excerpt = failure_excerpt(result, &services.redactor);
    if result.exit_code != TIMED_OUT {
        return excerpt;
    }
    let said = if result.stderr.is_empty() {
        String::new()
    } else {
        format!(" ({excerpt})")
    };
    format!(
        "timed out after {}; allow more with `image_bake_timeout:` in the config or `kinhin image prepare --timeout`{said}",
        duration(limit)
    )
}

/// Logs the end of what a script said: a record of what went into the image.
pub(crate) fn log_output(services: &Services, component: &str, what: &str, output: &str) {
    let tail = services.redactor.tail(output.trim(), LOGGED_OUTPUT);
    if !tail.is_empty() {
        services.log.info(component, &format!("{what} (tail): {tail}"));
    }
}

/// As the config writes it: `45m`.
fn duration(time: Duration) -> String {
    let seconds = time.as_secs();
    let units = [("d", 86_400), ("h", 3600), ("m", 60)];
    let unit = units
        .iter()
        .find(|(_, size)| seconds >= *size && seconds.is_multiple_of(*size));
    unit.map_or_else(
        || format!("{seconds}s"),
        |(unit, size)| format!("{}{unit}", seconds / size),
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    // TaskDuration.format
    #[test]
    fn a_limit_reads_as_in_the_config() {
        let times = [90, 60, 2700, 7200, 86_400].map(|seconds| duration(Duration::from_secs(seconds)));
        assert_eq!(times, ["90s", "1m", "45m", "2h", "1d"]);
    }
}
