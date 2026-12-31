//! The jobs of a Relay for people: one line for each, the newest first. `RelayJobsText`.

use serde_json::Value;

/// `page` is what the server lists: `{active, jobs, next}`.
pub(super) fn shown(page: &Value) -> String {
    let jobs = |key: &str| page.get(key).and_then(Value::as_array).into_iter().flatten();
    let active = jobs("active").map(|job| {
        let state = if job.get("startedAt").is_none_or(Value::is_null) {
            "waiting"
        } else {
            "running"
        };
        line("▸", job, &format!("  {state}"))
    });
    let finished = jobs("jobs").map(|job| {
        let mark = match text(job, "conclusion") {
            Some("success") => "✓",
            Some("failure") => "✗",
            Some("cancelled") => "⊘",
            _ => "·",
        };
        line(mark, job, "")
    });
    let mut lines: Vec<_> = active.chain(finished).collect();
    if lines.is_empty() {
        return "No jobs from this machine in the last week.".to_owned();
    }
    if let Some(next) = page.get("next").and_then(Value::as_i64) {
        lines.push(format!("\nOlder jobs: kinhin relay jobs --before {next}"));
    }
    lines.push("Steps for one job: kinhin relay jobs ID".to_owned());
    lines.join("\n")
}

fn line(mark: &str, job: &Value, state: &str) -> String {
    let id = match job.get("id") {
        Some(Value::String(id)) => id.clone(),
        Some(Value::Number(id)) => id.to_string(),
        _ => "?".to_owned(),
    };
    let name = text(job, "name").unwrap_or("job");
    let workflow = text(job, "workflow").map_or_else(String::new, |workflow| format!("{workflow} › "));
    let repository = text(job, "repo").unwrap_or_default();
    format!("{mark} {id}  {workflow}{name}{state}  {repository}")
        .trim_end()
        .to_owned()
}

fn text<'a>(job: &'a Value, key: &str) -> Option<&'a str> {
    job.get(key).and_then(Value::as_str)
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    #[test]
    fn each_job_has_a_line() {
        let page = json!({
            "active": [
                {"id": 9, "name": "build", "workflow": "CI", "repo": "acme/web", "startedAt": 5},
                {"id": "8", "startedAt": null},
            ],
            "jobs": [
                {"id": 7, "name": "test", "conclusion": "success", "repo": "acme/web"},
                {"id": 6, "conclusion": "failure"},
                {"id": 5, "conclusion": "cancelled"},
                {"conclusion": "neutral"},
            ],
            "next": 1234,
        });
        let expected = "▸ 9  CI › build  running  acme/web\n▸ 8  job  waiting\n✓ 7  test  acme/web\n✗ 6  job\n⊘ 5  job\n\
                        · ?  job\n\nOlder jobs: kinhin relay jobs --before 1234\n\
                        Steps for one job: kinhin relay jobs ID";
        assert_eq!(shown(&page), expected);
        let last = shown(&json!({"jobs": [{"id": 1}], "next": null}));
        assert_eq!(last, "· 1  job\nSteps for one job: kinhin relay jobs ID");
        assert_eq!(shown(&json!({})), "No jobs from this machine in the last week.");
    }
}
