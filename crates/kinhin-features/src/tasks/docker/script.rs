//! What the shell in a container reads.

use super::super::Attempt;
use super::super::host::{SECRETS_VARIABLE, quoted};

/// The folder that the command starts in, as a word of a shell.
pub(super) const WORK: &str = "\"$HOME/kinhin-task\"";
/// Makes it.
pub(super) const PREPARE: &str = "mkdir -p \"$HOME/kinhin-task\"\n";

/// The folders where images have their tools. A shell over `docker exec` does not have them all.
pub(crate) const PATHS: &str = r#"if [ -x /usr/libexec/path_helper ]; then eval "$(/usr/libexec/path_helper -s)"; fi
for kinhin_dir in /usr/local/bin /opt/homebrew/sbin /opt/homebrew/bin "$HOME/.local/share/mise/shims"; do
  case ":$PATH:" in *":$kinhin_dir:"*) ;; *) if [ -d "$kinhin_dir" ]; then PATH="$kinhin_dir:$PATH"; fi ;; esac
done
export PATH"#;

/// Lets the rest of a script use what `kinhin-toolchain install` installed. That program hands new paths and variables
/// over in the two files that a CI job reads between its steps. A task has one step, so this reads them at once. An image
/// without the program gets no function either, so a check of the tools still finds it missing.
const TOOLCHAIN: &str = r#"if command -v kinhin-toolchain >/dev/null 2>&1; then
kinhin-toolchain() {
  local kinhin_dir kinhin_line kinhin_status=0
  kinhin_dir=$(mktemp -d) || return 1
  GITHUB_PATH="$kinhin_dir/path" GITHUB_ENV="$kinhin_dir/env" command kinhin-toolchain "$@" || kinhin_status=$?
  if [ -f "$kinhin_dir/path" ]; then
    while IFS= read -r kinhin_line; do export PATH="$kinhin_line:$PATH"; done < "$kinhin_dir/path"
  fi
  if [ -f "$kinhin_dir/env" ]; then
    while IFS= read -r kinhin_line; do export "${kinhin_line?}"; done < "$kinhin_dir/env"
  fi
  rm -rf "$kinhin_dir"
  return "$kinhin_status"
}
fi"#;

/// The script of one try. The braces make the shell read all of it first, so a program that reads gets nothing instead of
/// the rest.
pub(super) fn of(attempt: &Attempt) -> String {
    let mut lines = vec![
        "exec 2>&1".to_owned(),
        "{".to_owned(),
        PATHS.to_owned(),
        TOOLCHAIN.to_owned(),
    ];
    let export = |name: &str, value: &str| format!("export {name}={}", quoted(value));
    let variables = attempt.environment.iter();
    lines.extend(variables.map(|(name, value)| export(name, value.expose())));
    lines.push(export("KINHIN_TASK", &attempt.task.name));
    lines.push(export("KINHIN_TASK_RUN_ID", &attempt.run));
    lines.push(export("KINHIN_TASK_ATTEMPT", &attempt.number.to_string()));
    if !attempt.secrets.is_empty() {
        lines.push(secrets(attempt));
    }
    lines.push(format!("cd {WORK} || exit 125"));
    lines.push(attempt.task.run.clone());
    lines.push("} </dev/null\n".to_owned());
    lines.join("\n")
}

/// Makes the files with the secrets. `printf` is part of the shell, so no value is an argument of a process. They are
/// outside the folder of the command, where its artifacts are looked for.
fn secrets(attempt: &Attempt) -> String {
    let files = attempt.secrets.iter().map(|(name, value)| {
        let value = printed(value.expose());
        format!("printf {value} > \"$kinhin_secrets/{name}\" || exit 1\n")
    });
    let files: String = files.collect();
    format!(
        "kinhin_secrets=\"$HOME/kinhin-secrets\"
rm -rf \"$kinhin_secrets\"
(umask 077
mkdir \"$kinhin_secrets\" || exit 1
{files}) || exit 125
trap \"rm -rf '$kinhin_secrets'\" EXIT
export {SECRETS_VARIABLE}=\"$kinhin_secrets\""
    )
}

/// The arguments with which `printf` writes `value`. A script cannot hold a NUL byte itself.
fn printed(value: &str) -> String {
    if value.contains('\0') {
        let escaped = value.replace('\\', r"\\").replace('\0', r"\0000");
        format!("'%b' {}", quoted(&escaped))
    } else {
        format!("'%s' {}", quoted(value))
    }
}
