//! What a command prints. `Output.swift` and `JSONOutput.swift`.
//!
//! Everything may carry text that a forge, a runner or a model wrote, so nothing of it can drive the terminal.

use std::io::Write;

use kinhin_core::terminal::{TerminalSanitizer, sanitize};
use serde::Serialize;
use serde_json::Value;

use crate::failure::Failure;

/// Standard output and standard error. A reader that went away is no failure: there is nobody left to tell.
pub(crate) struct Output {
    stdout: Box<dyn Write + Send>,
    stderr: Box<dyn Write + Send>,
    /// `--json` was given, so failures are documents too.
    is_json: bool,
    /// Each document is one line, for a reader that wants them as they come.
    is_in_lines: bool,
    /// Makes the text of a task harmless for the terminal it goes to. `None` when it goes to a file or a pipe.
    sanitizer: Option<TerminalSanitizer>,
}

/// What a failed command prints under `--json`.
#[derive(Serialize)]
struct ErrorDocument<'a> {
    code: u8,
    error: &'a str,
}

impl Output {
    pub(crate) fn new(stdout: Box<dyn Write + Send>, stderr: Box<dyn Write + Send>, shows_in_terminal: bool) -> Self {
        Self {
            stdout,
            stderr,
            is_json: false,
            is_in_lines: false,
            sanitizer: shows_in_terminal.then(TerminalSanitizer::default),
        }
    }

    pub(crate) fn use_json(&mut self, is_json: bool) {
        self.is_json = is_json;
    }

    pub(crate) fn use_json_lines(&mut self) {
        self.is_in_lines = true;
    }

    /// Prints `text` and a line break.
    pub(crate) fn print(&mut self, text: &str) {
        write_line(&mut *self.stdout, text);
    }

    /// Empties the terminal for the next view, and prints `end`, which is ours too.
    pub(crate) fn clear_screen(&mut self, end: &str) {
        write(&mut *self.stdout, &format!("\u{1b}[2J\u{1b}[H{end}"));
    }

    /// Prints `text` and stays behind it, for the answer.
    pub(crate) fn ask(&mut self, text: &str) {
        write(&mut *self.stdout, &sanitize(text));
    }

    /// Prints a piece of what a task wrote. A terminal gets its colours, but nothing that drives it. A pipe gets the text as
    /// it is. `TaskTerminalOutput.append`
    pub(crate) fn print_task_text(&mut self, text: &str) {
        match &mut self.sanitizer {
            Some(sanitizer) => write(&mut *self.stdout, &sanitizer.append(text)),
            None => write(&mut *self.stdout, text),
        }
    }

    /// Ends the text of a task, whose colours end with it. `TaskTerminalOutput.finish`
    pub(crate) fn end_task_text(&mut self) {
        if let Some(sanitizer) = &mut self.sanitizer {
            write(&mut *self.stdout, sanitizer.finish());
        }
    }

    /// Prints `text` for the user, not for a script that reads the output.
    pub(crate) fn note(&mut self, text: &str) {
        write_line(&mut *self.stderr, text);
    }

    /// Prints `line`, a message of a protocol, as it is. Only for one that has no text in it that could drive a terminal, or
    /// that no terminal gets.
    pub(crate) fn print_message(&mut self, line: &str) {
        write(&mut *self.stdout, &format!("{line}\n"));
    }

    /// Prints a problem that does not stop the command. It goes to standard error, so that a document stays readable.
    pub(crate) fn warn(&mut self, text: &str) {
        self.note(&format!("warning: {text}"));
    }

    /// Prints `document` as JSON with sorted keys, indented unless [`use_json_lines`](Self::use_json_lines) was called.
    pub(crate) fn print_json(&mut self, document: &impl Serialize) {
        // The keys of a `Value` are sorted. The documents here have text for keys and no numbers JSON cannot hold, which
        // is all that can fail.
        let document = serde_json::to_value(document).unwrap_or(Value::Null);
        let text = if self.is_in_lines {
            format!("{document}")
        } else {
            format!("{document:#}")
        };
        self.print(&text);
    }

    /// Says why the command failed, and returns its exit code.
    pub(crate) fn fail(&mut self, failure: &Failure) -> u8 {
        let Failure { message, code } = failure;
        if self.is_json {
            self.print_json(&ErrorDocument {
                code: *code,
                error: message,
            });
        } else {
            write_line(&mut *self.stderr, &format!("kinhin: {message}"));
        }
        *code
    }
}

fn write_line(stream: &mut dyn Write, text: &str) {
    write(stream, &format!("{}\n", sanitize(text)));
}

fn write(stream: &mut dyn Write, text: &str) {
    stream.write_all(text.as_bytes()).and_then(|()| stream.flush()).ok();
}
