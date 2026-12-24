//! What to say about a command that failed.

use kinhin_domain::ShellResult;
use unicode_segmentation::UnicodeSegmentation;

use crate::redact::LogRedactor;

/// What apt and debconf print at every run on a minimal image. It says nothing about the failure.
const NOISE: [&str; 5] = [
    "debconf:",
    "dpkg-preconfigure",
    "apt-utils",
    "Selecting previously",
    "Preparing to unpack",
];
/// How much is shown at most.
const LINES: usize = 8;
const CHARACTERS: usize = 700;

/// The part of standard error worth showing: its last lines, because a script that fails ends with the error. Masked
/// before it is cut.
#[must_use]
pub fn failure_excerpt(result: &ShellResult, redactor: &LogRedactor) -> String {
    let masked = redactor.masked_end(&result.stderr);
    let lines: Vec<&str> = masked
        .lines()
        .map(str::trim)
        .filter(|line| !line.is_empty() && !NOISE.iter().any(|noise| line.contains(noise)))
        .collect();
    if result.stderr.is_empty() {
        return format!("no error output (exit {})", result.exit_code);
    }
    if lines.is_empty() {
        return format!("exit {}", result.exit_code);
    }
    let shown = lines
        .get(lines.len().saturating_sub(LINES)..)
        .unwrap_or_default()
        .join("\n");
    let surplus = shown.graphemes(true).count().saturating_sub(CHARACTERS);
    shown.graphemes(true).skip(surplus).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn it_shows_the_last_lines_that_say_something() {
        let redactor = LogRedactor::new().unwrap();
        redactor.register_secret("unprefixed0secret");
        let many: Vec<String> = (0..20).map(|line| format!("line {line}")).collect();
        let many = many.join("\n");
        let long = "x".repeat(300) + "unprefixed0secret" + &".".repeat(690);
        for (stderr, expected) in [
            ("", "no error output (exit 3)"),
            (" \n", "exit 3"),
            ("debconf: falling back\n", "exit 3"),
            ("Selecting previously unselected\n  E: no space \r\n\n", "E: no space"),
            (
                &many,
                "line 12\nline 13\nline 14\nline 15\nline 16\nline 17\nline 18\nline 19",
            ),
            ("bad token unprefixed0secret", "bad token [REDACTED]"),
            (&long, &("[REDACTED]".to_owned() + &".".repeat(690))),
        ] {
            let result = ShellResult {
                exit_code: 3,
                stderr: stderr.to_owned(),
                ..ShellResult::default()
            };
            assert_eq!(failure_excerpt(&result, &redactor), expected);
        }
    }
}
