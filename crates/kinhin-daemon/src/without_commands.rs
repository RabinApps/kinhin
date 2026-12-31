//! Leaves the command of the command line out of messages, for a client that has buttons instead. A request asks for that
//! with `withoutCommands`.
//!
//! Every message ends with what to type, such as "the token was refused. Fix: kinhin auth set --account work". A second
//! text for each of them would have to be kept in step with the first. So the part of the sentence that names a command
//! of kinhin goes, just before the answer is sent.

use kinhin_schema::Base64Json;
use serde_json::Value;

/// The members of an answer that are sentences of kinhin. Others can hold what the user wrote, such as the script of a
/// task, or are a command on purpose (`fix`, `command`).
const SENTENCES: [&str; 24] = [
    "detail",
    "diskPressureNotice",
    "error",
    "explanation",
    "hostWouldBlock",
    "imageNotice",
    "lastError",
    "lastFailure",
    "message",
    "note",
    "notes",
    "placeProblem",
    "problem",
    "problems",
    "reason",
    "reloadProblem",
    "secretsProblem",
    "strictRefusal",
    "summary",
    "toolProblems",
    "unattributedReason",
    "waitingFor",
    "warning",
    "warnings",
];
/// What a command begins with where it stands in backticks.
const QUOTED: [&str; 2] = ["`kinhin ", "`sudo kinhin "];
/// What stands before one without them, such as in "Fix: kinhin auth set".
const BARE: &str = ": kinhin ";
/// The commands that messages name without backticks. Elsewhere the word after "kinhin" is just the next one.
const COMMANDS: [&str; 7] = ["auth", "daemon", "image", "recipe", "setup", "start", "stop"];
/// Where a part of a sentence begins. The last one that comes before the command counts.
const BEGINS: [&str; 6] = [" — ", "; ", ". ", " (", ", then ", "\n"];
/// Where it ends.
const ENDS: [&str; 4] = [" — ", "; ", ". ", "\n"];

/// The document of an answer, without the commands in its sentences.
pub(crate) fn in_answer(document: Base64Json) -> Base64Json {
    let read = serde_json::from_slice(document.document());
    read.map_or(document, |mut answer| {
        clean(&mut answer);
        Base64Json::from_document(answer.to_string().into_bytes())
    })
}

/// Takes the commands out of every sentence in `answer`.
fn clean(answer: &mut Value) {
    match answer {
        Value::Array(items) => items.iter_mut().for_each(clean),
        Value::Object(members) => {
            for (name, value) in members {
                if SENTENCES.contains(&name.as_str()) {
                    clean_sentences(value);
                }
                clean(value);
            }
        }
        _ => {}
    }
}

fn clean_sentences(value: &mut Value) {
    match value {
        Value::String(text) => *text = in_text(text),
        Value::Array(items) => items
            .iter_mut()
            .filter(|item| item.is_string())
            .for_each(clean_sentences),
        _ => {}
    }
}

/// `text` without the parts that name a command. A text that is nothing else stays as it is.
pub(crate) fn in_text(text: &str) -> String {
    let mut left = text.to_owned();
    while let Some(shorter) = without_first(&left) {
        left = shorter;
    }
    left
}

/// `None` when there is no command, or nothing but its part.
fn without_first(text: &str) -> Option<String> {
    let at = command_at(text)?;
    let (before, after) = text.split_at_checked(at).unwrap_or_default();
    // "There is no image 'x': kinhin image prepare" has no part of its own for the command.
    let bare = after.starts_with(BARE).then_some((before.len(), ": "));
    let (begin, separator) = part_begin(before).or(bare)?;
    let kept = text.get(..begin).unwrap_or_default();
    let rest = match separator {
        " (" => after.split_once(')').map_or("", |(_, rest)| rest),
        _ => part_end(after).and_then(|end| after.get(end..)).unwrap_or_default(),
    };
    (!kept.trim().is_empty()).then(|| format!("{kept}{rest}"))
}

/// Where the first command stands.
fn command_at(text: &str) -> Option<usize> {
    let quoted = QUOTED.iter().filter_map(|start| text.find(start));
    let bare = text.match_indices(BARE).find(|(at, _)| {
        let rest = text.get(at + BARE.len()..).unwrap_or_default();
        let word = rest.split(|letter: char| !letter.is_ascii_lowercase()).next();
        word.is_some_and(|word| COMMANDS.contains(&word))
    });
    quoted.chain(bare.map(|(at, _)| at)).min()
}

/// Where the part at the end of `before` begins, and with what. A bracket that is closed again is none.
fn part_begin(before: &str) -> Option<(usize, &'static str)> {
    let begins = BEGINS.iter().filter_map(|separator| {
        let mut places = before.rmatch_indices(separator).map(|(at, _)| at);
        let is_open = |at: &usize| *separator != " (" || !before.get(*at..).is_some_and(|rest| rest.contains(')'));
        places.find(is_open).map(|at| (at, *separator))
    });
    begins.max_by_key(|(at, _)| *at)
}

fn part_end(after: &str) -> Option<usize> {
    ENDS.iter().filter_map(|separator| after.find(separator)).min()
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::*;

    #[test]
    fn a_message_keeps_what_happened_and_loses_what_to_type() {
        for (text, expected) in [
            (
                "The workspace has no room. Make room by deleting a finished image nobody needs with: kinhin recipe delete NAME --image",
                "The workspace has no room",
            ),
            (
                "account 'main' has no token stored — run: kinhin auth set --account main",
                "account 'main' has no token stored",
            ),
            (
                "GitHub rejected the token (401). Check it with `kinhin auth status` — it may be expired or lack the \
                 required scopes. Fix: kinhin auth set",
                "GitHub rejected the token (401) — it may be expired or lack the required scopes",
            ),
            (
                "PAT was rejected (401) — expired or revoked. Fix: kinhin auth set --account work",
                "PAT was rejected (401) — expired or revoked",
            ),
            (
                "no queued job 'x': it may have already started (run `kinhin queue` for the current list)",
                "no queued job 'x': it may have already started",
            ),
            ("2 fixes need approval — run `kinhin heal`", "2 fixes need approval"),
            (
                "ci:1: a newer ubuntu is available; run `kinhin image update --apply --image ci:1` or set \
                 image.auto_update; until then nothing changes",
                "ci:1: a newer ubuntu is available; until then nothing changes",
            ),
            (
                "strict refuses x; isolation: shared lets them run (`kinhin doctor` says why)",
                "strict refuses x; isolation: shared lets them run",
            ),
            (
                "delete it with its runtime (`tart delete` or `docker rm -f`), then `kinhin cleanup --vms`",
                "delete it with its runtime (`tart delete` or `docker rm -f`)",
            ),
            (
                "Docker refuses this user. First run `sudo kinhin sandbox setup` (it asks). Then log in again",
                "Docker refuses this user. Then log in again",
            ),
            (
                "there is no Docker image 'x': kinhin image prepare --docker",
                "there is no Docker image 'x'",
            ),
        ] {
            assert_eq!(in_text(text), expected);
        }
    }

    #[test]
    fn a_text_without_a_command_or_with_nothing_else_stays() {
        for text in [
            "",
            "GitLab 15.1 is too old: kinhin needs GitLab 16.0 or later",
            "the image `kinhin-docker` is there; `tart list` shows it",
            "`kinhin start` tries again",
            ". Fix: kinhin auth set",
        ] {
            assert_eq!(in_text(text), text);
        }
    }

    #[test]
    fn an_answer_that_is_no_document_stays() {
        let odd = Base64Json::from_document(vec![0xFF]);
        assert_eq!(in_answer(odd.clone()), odd);
    }

    #[test]
    fn only_sentences_of_kinhin_are_changed() {
        let command = "no token; store one with `kinhin auth set`";
        let mut answer = json!({
            "alerts": [{"message": command, "source": "x"}],
            "warnings": [command, 7],
            "problem": null,
            "task": {"run": command, "fix": command},
        });
        clean(&mut answer);
        let expected = json!({
            "alerts": [{"message": "no token", "source": "x"}],
            "warnings": ["no token", 7],
            "problem": null,
            "task": {"run": command, "fix": command},
        });
        assert_eq!(answer, expected);
    }
}
