//! What a script says about itself: its language and the commands that it calls. `TaskAnalyzer+Script.swift`.
//!
//! This is no parser of a shell. It only has to find the programs that a person sees in the script at a glance.

use std::collections::BTreeSet;

/// The language of a script that a task can run as it is.
pub(super) const SHELL: &str = "Shell";

/// Words that a shell reads as syntax and not as a program.
const KEYWORDS: [&str; 15] = [
    "if", "then", "else", "elif", "fi", "for", "while", "until", "select", "do", "done", "case", "esac", "in",
    "function",
];

/// Programs that run the command behind them.
const WRAPPERS: [&str; 7] = ["sudo", "env", "time", "nohup", "command", "exec", "xcrun"];

/// The language that the first line of `script` names.
pub(super) fn language(script: &str) -> Option<&'static str> {
    let first = script.lines().map(str::trim).find(|line| !line.is_empty())?;
    let words = first.strip_prefix("#!")?.split_whitespace();
    // `#!/usr/bin/env -S python3 -u`: neither `env` nor an option is the interpreter.
    let mut words = words.filter(|word| !word.starts_with('-') && !["/usr/bin/env", "env"].contains(word));
    Some(match last_part(words.next()?) {
        "python" | "python3" => "Python",
        "node" | "bun" => "JavaScript",
        "deno" => "TypeScript",
        "bash" | "sh" | "zsh" => SHELL,
        "ruby" => "Ruby",
        "swift" => "Swift",
        "lua" => "Lua",
        "php" => "PHP",
        "julia" => "Julia",
        "perl" => "Perl",
        _ => return None,
    })
}

/// The programs that `script` calls, each once and in their order. A function of its own is none.
pub(in crate::tasks) fn commands(script: &str) -> Vec<String> {
    let functions: BTreeSet<&str> = script.lines().filter_map(function_name).collect();
    let mut commands: Vec<String> = Vec::new();
    for line in script.lines().map(str::trim) {
        if line.starts_with('#') || is_case_pattern(line) {
            continue;
        }
        for command in segments(line).iter().filter_map(|words| command_of(words)) {
            if !functions.contains(command) && !commands.iter().any(|known| known == command) {
                commands.push(command.to_owned());
            }
        }
    }
    commands
}

/// The name in a line such as `build() {` or `function build() {`.
fn function_name(line: &str) -> Option<&str> {
    let line = line.trim_start();
    let named = line
        .strip_prefix("function")
        .filter(|rest| rest.starts_with(char::is_whitespace));
    let line = named.unwrap_or(line).trim_start();
    let end = line.find(|c: char| !c.is_alphanumeric() && c != '_')?;
    let (name, rest) = line.split_at_checked(end).unwrap_or_default();
    (!name.is_empty() && rest.trim_start().starts_with("()")).then_some(name)
}

/// Whether a line is `start)`, `start|stop)` or `*)`, which runs nothing.
fn is_case_pattern(line: &str) -> bool {
    line.ends_with(')') && !line.contains(char::is_whitespace)
}

/// The words of each command in a line. What is in quotes stays in one word, and nothing in there ends a command.
fn segments(line: &str) -> Vec<Vec<String>> {
    let (mut segments, mut words) = (Vec::new(), Vec::new());
    let (mut word, mut quote): (Option<String>, Option<char>) = (None, None);
    for character in line.chars() {
        match (quote, character) {
            (Some(open), _) if open == character => quote = None,
            (None, '\'' | '"') => {
                quote = Some(character);
                word.get_or_insert_default();
            }
            (None, ';' | '|' | '&') => {
                words.extend(word.take());
                // Between the two of `&&` is an empty one, which names nothing.
                segments.push(std::mem::take(&mut words));
            }
            (None, _) if character.is_whitespace() => words.extend(word.take()),
            (Some(_) | None, _) => word.get_or_insert_default().push(character),
        }
    }
    words.extend(word);
    segments.push(words);
    segments
}

/// The program that `words` run, behind `NAME=value` and [`WRAPPERS`].
fn command_of(words: &[String]) -> Option<&str> {
    let is_before = |word: &&String| {
        let is_variable = word.contains('=') && !word.starts_with('=');
        is_variable || WRAPPERS.contains(&word.as_str())
    };
    let first = words.iter().find(|word| !is_before(word))?;
    let name = last_part(first).trim_matches(['(', ')']);
    (is_tool_name(name) && !KEYWORDS.contains(&name)).then_some(name)
}

fn last_part(path: &str) -> &str {
    path.rsplit('/').find(|part| !part.is_empty()).unwrap_or_default()
}

/// Whether a check may look for `name`: nothing in it means anything to a shell.
fn is_tool_name(name: &str) -> bool {
    let is_allowed = |c: char| c.is_ascii_alphanumeric() || matches!(c, '.' | '_' | '+' | '-');
    !name.is_empty() && name.chars().all(is_allowed)
}

/// The environment variables that `script` reads, as it writes them: `$NAME` and `${NAME}`. Only those in capitals: others
/// are its own, and so is `$LASTEXITCODE` of PowerShell.
pub(super) fn variables(script: &str) -> Vec<String> {
    let mut names = BTreeSet::new();
    for rest in script.split('$').skip(1) {
        let (open, name) = rest.strip_prefix('{').map_or(("", rest), |name| ("{", name));
        let is_part = |c: char| c.is_ascii_uppercase() || c.is_ascii_digit() || c == '_';
        let length = name.find(|c| !is_part(c)).unwrap_or(name.len());
        let (name, behind) = name.split_at_checked(length).unwrap_or_default();
        if !name.is_empty() && name != "LASTEXITCODE" && !name.starts_with(|c: char| c.is_ascii_digit()) {
            let close = if behind.starts_with('}') { "}" } else { "" };
            names.insert(format!("${open}{name}{close}"));
        }
    }
    names.into_iter().collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_first_line_names_the_language() {
        let cases = [
            ("#!/usr/bin/env python3\nimport json", "Python"),
            ("\n  #!/bin/sh -e\n", "Shell"),
            ("#!/usr/bin/env -S deno run", "TypeScript"),
            ("#!/usr/local/bin/node", "JavaScript"),
            ("#!ruby", "Ruby"),
            ("#!swift", "Swift"),
            ("#!lua", "Lua"),
            ("#!php", "PHP"),
            ("#!julia", "Julia"),
            ("#!perl", "Perl"),
            ("#!awk", ""),
            ("#!/usr/bin/env", ""),
            ("echo", ""),
            ("", ""),
        ];
        for (script, expected) in cases {
            assert_eq!(language(script).unwrap_or_default(), expected, "{script}");
        }
    }

    #[test]
    fn commands_are_found_behind_what_stands_before_them() {
        let script = "kinhin-toolchain install node@22\nnpm ci\njq . package.json && docker build .";
        assert_eq!(commands(script), ["kinhin-toolchain", "npm", "jq", "docker"]);
        let script = "A=1 sudo /usr/bin/go test | tee x; (cd web)\nif true; then\n go vet\nfi\nenv\n$(whoami)\n/";
        assert_eq!(commands(script), ["go", "tee", "cd"]);
    }

    #[test]
    fn functions_patterns_comments_and_quotes_are_no_commands() {
        let script = "# make it\nbuild() {\n  jq . a\n}\nfunction deploy () {\n  docker start app\n}\nfunction x\n\
                      case \"$1\" in\n  start|stop)\n    docker ps\n    ;;\n  *)\n    echo \"please run: make\"\n\
                      esac\nbuild\ntargets=\"npm and jq\" '' \"g\"o\nfunctional";
        assert_eq!(commands(script), ["jq", "docker", "echo", "functional"]);
    }

    #[test]
    fn variables_in_capitals_are_those_of_the_environment() {
        let script = "curl -H \"$API_TOKEN\" ${REPORT_URL} ${HOME:-x} $1 $lower $(date) $_A ${API_TOKEN $API_TOKEN";
        assert_eq!(
            variables(script),
            ["$API_TOKEN", "$_A", "${API_TOKEN", "${HOME", "${REPORT_URL}"]
        );
        assert!(variables("echo hi").is_empty());
        assert!(variables("if ($LASTEXITCODE) { exit $LASTEXITCODE }").is_empty());
    }
}
