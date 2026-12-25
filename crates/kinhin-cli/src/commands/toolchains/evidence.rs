//! Why a project needs what it needs, for people. `ToolchainsDetectCommand.evidenceTable`

/// The longest entry that the reasons are lined up behind.
const WIDEST: usize = 24;

/// What was found in the files of a project.
#[derive(Default)]
pub(super) struct Evidence<'a> {
    /// The entry, the file, and what that says.
    pub(super) findings: Vec<[&'a str; 3]>,
    pub(super) unmatched: &'a [String],
    pub(super) advice: Option<&'a str>,
}

impl Evidence<'_> {
    pub(super) fn lines(&self) -> Vec<String> {
        let longest = self.findings.iter().map(|[spec, ..]| spec.chars().count() + 2).max();
        let width = longest.unwrap_or_default().min(WIDEST);
        let reasons = self.findings.iter().map(|[spec, source, reason]| {
            let width = width.max(spec.chars().count() + 2);
            format!("  {spec:width$}{source}: {reason}")
        });
        let mut lines: Vec<_> = reasons.collect();
        if !self.unmatched.is_empty() {
            lines.push(format!("not in the catalog (skipped): {}", self.unmatched.join(", ")));
        }
        lines.extend(self.advice.map(|advice| format!("recommendation: {advice}")));
        if self.findings.is_empty() && self.advice.is_none() {
            lines.push("no toolchains detected".to_owned());
        }
        lines
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_long_entry_does_not_push_the_others_away() {
        let long = "x".repeat(30);
        let evidence = Evidence {
            findings: vec![["go", "go.mod", "go 1"], [&long, "a", "b"]],
            ..Evidence::default()
        };
        let go = format!("  go{}go.mod: go 1", " ".repeat(22));
        assert_eq!(evidence.lines(), [go, format!("  {long}  a: b")]);
        assert_eq!(Evidence::default().lines(), ["no toolchains detected"]);
    }
}
