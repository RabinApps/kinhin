//! The few expressions of GitHub Actions that a test understands. Anything else is told, and never guessed.
//! `ExpressionEvaluator.swift`.

use std::collections::BTreeMap;

/// What `github.workspace`, `runner.os` and `runner.arch` stand for.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) struct Surroundings {
    pub(super) workspace: String,
    pub(super) os: String,
    pub(super) arch: String,
}

impl Surroundings {
    /// `text` with the expressions that are known replaced. What there is to know about the rest goes to `notices`.
    pub(super) fn expand(&self, text: &str, env: &BTreeMap<String, String>, notices: &mut Vec<String>) -> String {
        let mut expanded = String::new();
        let mut rest = text;
        let mut knows_all = true;
        while let Some((before, after)) = rest.split_once("${{") {
            expanded.push_str(before);
            let (inner, end, tail) = match after.split_once("}}") {
                Some((inner, tail)) => (inner, "}}", tail),
                None => (after, "", ""),
            };
            if let Some(value) = self.value(inner.trim(), env, notices).filter(|_| !end.is_empty()) {
                expanded.push_str(&value);
            } else {
                knows_all = false;
                expanded.extend(["${{", inner, end]);
            }
            rest = tail;
        }
        expanded.push_str(rest);
        if !knows_all {
            add(notices, "unknown expression left literal".to_owned());
        }
        expanded
    }

    fn value(&self, expression: &str, env: &BTreeMap<String, String>, notices: &mut Vec<String>) -> Option<String> {
        if let Some(name) = expression.strip_prefix("env.").filter(|name| is_variable(name)) {
            return Some(env.get(name).cloned().unwrap_or_default());
        }
        if let Some(name) = expression.strip_prefix("secrets.").filter(|name| is_variable(name)) {
            let notice = format!("secrets are unavailable locally; {name} expanded to an empty string");
            add(notices, notice);
            return Some(String::new());
        }
        match expression {
            "github.workspace" => Some(self.workspace.clone()),
            "runner.os" => Some(self.os.clone()),
            "runner.arch" => Some(self.arch.clone()),
            _ => None,
        }
    }

    /// Adds the variables of `more`, which can use those that are there.
    pub(super) fn add_variables(
        &self,
        env: &mut BTreeMap<String, String>,
        more: &BTreeMap<String, String>,
        notices: &mut Vec<String>,
    ) {
        let expand = |(name, value): (&String, &String)| (name.clone(), self.expand(value, env, notices));
        let more: Vec<_> = more.iter().map(expand).collect();
        env.extend(more);
    }
}

/// Adds `notice` unless it is there.
pub(super) fn add(notices: &mut Vec<String>, notice: String) {
    if !notices.contains(&notice) {
        notices.push(notice);
    }
}

/// Whether a shell can have a variable with this name.
pub(super) fn is_variable(name: &str) -> bool {
    let is_letter = |c: char| c.is_ascii_alphabetic() || c == '_';
    name.starts_with(is_letter) && name.chars().all(|c| is_letter(c) || c.is_ascii_digit())
}

/// What the `if:` of a step means for it.
#[derive(Clone, Debug, PartialEq, Eq)]
pub(super) enum Verdict {
    Runs,
    /// It is skipped on purpose, for this reason.
    Skipped(String),
    /// It is skipped because nobody here can tell.
    Unsupported(String),
}

/// Reads `condition`, after an earlier step has failed or not. Bare or in `${{ }}`, in any case.
pub(super) fn judge(condition: Option<&str>, has_failed: bool) -> Verdict {
    let Some(raw) = condition else {
        return after(has_failed);
    };
    let bare = raw.replace("${{", "").replace("}}", "");
    let bare = bare.trim().to_lowercase();
    let is_met = match bare.as_str() {
        "always()" => true,
        "failure()" => has_failed,
        "false" | "cancelled()" => false,
        "true" => return after(has_failed),
        "success()" => !has_failed,
        _ => return Verdict::Unsupported(format!("unsupported condition '{raw}' skipped")),
    };
    if is_met {
        Verdict::Runs
    } else {
        Verdict::Skipped(format!("condition {bare} evaluated false"))
    }
}

/// A step that does not name a failure is only for a job without one.
fn after(has_failed: bool) -> Verdict {
    if has_failed {
        Verdict::Skipped("skipped after a previous step failed".to_owned())
    } else {
        Verdict::Runs
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn expand(text: &str) -> (String, Vec<String>) {
        let surroundings = Surroundings {
            workspace: "/repo".to_owned(),
            os: "Linux".to_owned(),
            arch: "ARM64".to_owned(),
        };
        let env = BTreeMap::from([("GREETING".to_owned(), "hi ${{ runner.os }}".to_owned())]);
        let mut notices = Vec::new();
        (surroundings.expand(text, &env, &mut notices), notices)
    }

    /// `ExpressionEvaluatorTests`, the first four
    #[test]
    fn known_expressions_are_replaced() {
        let none = Vec::<String>::new();
        let text = "cd ${{ github.workspace }} && echo ${{runner.os}}/${{ runner.arch }} [${{ env.NOPE }}]";
        assert_eq!(
            expand(text),
            ("cd /repo && echo Linux/ARM64 []".to_owned(), none.clone())
        );
        // What came out of one is not read again.
        assert_eq!(
            expand("${{ env.GREETING }}!"),
            ("hi ${{ runner.os }}!".to_owned(), none)
        );
        let (text, notices) = expand("a=${{ secrets.TOKEN }} b=${{ secrets.TOKEN }} c=${{secrets.OTHER}}");
        assert_eq!(text, "a= b= c=");
        let expected = [
            "secrets are unavailable locally; TOKEN expanded to an empty string",
            "secrets are unavailable locally; OTHER expanded to an empty string",
        ];
        assert_eq!(notices, expected);
    }

    #[test]
    fn unknown_expressions_stay_and_are_told_once() {
        for text in [
            "echo ${{ github.sha }} ${{ runner.temp }}",
            "${{ env.A-B }}",
            "${{ secrets.1 }}",
            "a ${{ runner.os",
        ] {
            let (same, notices) = expand(text);
            assert_eq!(
                (same.as_str(), notices.as_slice()),
                (text, &["unknown expression left literal".to_owned()][..])
            );
        }
    }

    #[test]
    fn a_condition_heeds_an_earlier_failure() {
        let skipped = |why: &str| Verdict::Skipped(why.to_owned());
        let earlier = "skipped after a previous step failed";
        for (condition, unharmed, failed) in [
            (None, Verdict::Runs, skipped(earlier)),
            (Some("true"), Verdict::Runs, skipped(earlier)),
            (
                Some("false"),
                skipped("condition false evaluated false"),
                skipped("condition false evaluated false"),
            ),
            (
                Some("${{success()}}"),
                Verdict::Runs,
                skipped("condition success() evaluated false"),
            ),
            (Some("${{ Always() }}"), Verdict::Runs, Verdict::Runs),
            (
                Some("failure()"),
                skipped("condition failure() evaluated false"),
                Verdict::Runs,
            ),
            (
                Some("cancelled()"),
                skipped("condition cancelled() evaluated false"),
                skipped("condition cancelled() evaluated false"),
            ),
        ] {
            assert_eq!([judge(condition, false), judge(condition, true)], [unharmed, failed]);
        }
        let condition = "github.ref == 'refs/heads/main'";
        let why = "unsupported condition 'github.ref == 'refs/heads/main'' skipped";
        assert_eq!(judge(Some(condition), false), Verdict::Unsupported(why.to_owned()));
    }
}
