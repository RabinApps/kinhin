//! What went wrong in an image build, in one line.
//!
//! `docker build` and `container build` print the steps, the Dockerfile and the same error several times over. What the
//! failed step said last is the cause.

use kinhin_domain::ShellResult;

/// Starts the part of the output that repeats what the failed step said.
const STEP: &str = " > [";
/// Ends it.
const RULE: &str = "------";
/// What `BuildKit` puts before its error, from the outside in.
const WRAPPING: [&str; 3] = ["ERROR: ", "failed to build: ", "failed to solve: "];

/// The line of a failed `docker build` or `container build` that says why, not masked. `None` when it said nothing.
#[must_use]
pub fn build_failure(result: &ShellResult) -> Option<&str> {
    let texts = [result.stderr.as_str(), result.stdout.as_str()];
    let mut of_step = texts.into_iter().filter_map(said_by_step);
    of_step
        .next()
        .or_else(|| texts.into_iter().find_map(last_error))
        .or_else(|| texts.into_iter().find_map(last_line))
}

fn last_line(text: &str) -> Option<&str> {
    let mut lines = text.lines().map(str::trim);
    lines.rfind(|line| !line.is_empty())
}

/// The last line of the failed step, without the time in front of it. A step that downloads a base image says nothing.
fn said_by_step(text: &str) -> Option<&str> {
    let (_, part) = text.rsplit_once(STEP)?;
    let (_, said) = part.split_once('\n')?;
    let said = said.split_once(RULE).map_or(said, |(said, _)| said);
    let line = last_line(said)?;
    let timed = line.split_once(' ').filter(|(time, _)| time.parse::<f64>().is_ok());
    Some(timed.map_or(line, |(_, line)| line.trim()))
}

fn last_error(text: &str) -> Option<&str> {
    let mut lines = text.lines();
    let line = lines.rfind(|line| line.starts_with("ERROR: "))?;
    let bare = |line, wrapping| str::strip_prefix(line, wrapping).unwrap_or(line);
    Some(WRAPPING.into_iter().fold(line, bare).trim())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn failed(stdout: &str, stderr: &str) -> ShellResult {
        ShellResult {
            exit_code: 1,
            stdout: stdout.to_owned(),
            stderr: stderr.to_owned(),
        }
    }

    // Both as docker buildx 0.39 prints them.
    #[test]
    fn the_cause_is_what_the_failed_step_said_last() {
        let step = r#"#5 [2/2] RUN go mod download
#5 0.423 go: downloading github.com/google/nftables v0.3.0
#5 ERROR: process "/bin/sh -c go mod download" did not complete successfully: exit code: 1
------
 > [2/2] RUN go mod download:
0.423 go: downloading github.com/google/nftables v0.3.0
0.551 go: github.com/google/nftables@v0.3.0: dial tcp: lookup proxy.golang.org: no such host
------
Dockerfile:2
--------------------
   1 |     FROM golang
   2 | >>> RUN go mod download
--------------------
ERROR: failed to build: failed to solve: process "/bin/sh -c go mod download" did not complete successfully: exit code: 1
"#;
        let expected = "go: github.com/google/nftables@v0.3.0: dial tcp: lookup proxy.golang.org: no such host";
        assert_eq!(build_failure(&failed("", step)), Some(expected));
        // Apple's `container` has it on the other output.
        assert_eq!(build_failure(&failed(step, "\n")), Some(expected));
        let untimed = step.replace("0.551 go:", "go:");
        assert_eq!(build_failure(&failed("", &untimed)), Some(expected));
    }

    #[test]
    fn a_step_that_said_nothing_leaves_the_error_of_the_build() {
        let base = r#"#2 [internal] load metadata for docker.io/library/golang:1
#2 ERROR: failed to do request: Head "https://registry-1.docker.io": no such host
------
 > [internal] load metadata for docker.io/library/golang:1:
------
Dockerfile:1
--------------------
   1 | >>> FROM golang:1
--------------------
ERROR: failed to build: failed to solve: golang:1: failed to resolve source metadata: no such host
"#;
        assert_eq!(
            build_failure(&failed("", base)),
            Some("golang:1: failed to resolve source metadata: no such host")
        );
    }

    #[test]
    fn any_other_output_gives_its_last_line() {
        let cut = " > [2/2] RUN x";
        for (stdout, stderr, expected) in [
            (
                "Step 1/2\n",
                "one\nThe command returned 1\n\n",
                Some("The command returned 1"),
            ),
            ("no room\n", " \n", Some("no room")),
            ("", cut, Some("> [2/2] RUN x")),
            ("", "", None),
        ] {
            assert_eq!(build_failure(&failed(stdout, stderr)), expected);
        }
    }
}
