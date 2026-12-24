//! The result of a command.

use crate::text::{is_newline, trim_spaces};

/// A completed command, on the host or inside an instance.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct ShellResult {
    /// The exit status.
    pub exit_code: i32,
    /// What it wrote to standard output.
    pub stdout: String,
    /// What it wrote to standard error. May hold a secret: mask it before it goes into a message.
    pub stderr: String,
}

impl ShellResult {
    /// Whether it exited with 0.
    #[must_use]
    pub const fn succeeded(&self) -> bool {
        self.exit_code == 0
    }

    /// The non-empty lines of standard output, trimmed (ids, names, references).
    pub fn output_lines(&self) -> impl Iterator<Item = &str> {
        self.stdout
            .split(is_newline)
            .map(trim_spaces)
            .filter(|line| !line.is_empty())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_zero_is_success() {
        assert!(ShellResult::default().succeeded());
        assert!(
            !ShellResult {
                exit_code: 1,
                ..ShellResult::default()
            }
            .succeeded()
        );
        assert!(
            !ShellResult {
                exit_code: -9,
                ..ShellResult::default()
            }
            .succeeded()
        );
    }

    #[test]
    fn output_lines_are_trimmed_and_never_empty() {
        let result = ShellResult {
            stdout: "\n a b \r\n\t\nc\u{2028}d".to_owned(),
            ..ShellResult::default()
        };
        assert_eq!(result.output_lines().collect::<Vec<_>>(), ["a b", "c", "d"]);
    }
}
