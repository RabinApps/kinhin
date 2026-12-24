//! `flags:`: more arguments for `container run`.

use crate::error::Result;

/// The options that kinhin gives itself, or that start no runner, in every spelling Apple container reads.
const MANAGED: [(&[&str], &str); 10] = [
    (&["--name"], "kinhin names each runner container"),
    (
        &["--rm", "--remove"],
        "kinhin already removes each runner container when it stops",
    ),
    (
        &["--detach", "-d"],
        "kinhin already starts each runner container detached",
    ),
    (&["--cpus", "-c"], "kinhin sets it from cpus"),
    (&["--memory", "-m"], "kinhin sets it from memory_gb"),
    (&["--platform"], "kinhin sets it from platform"),
    (&["--arch", "-a"], "kinhin sets the architecture from platform"),
    (&["--os"], "Apple container runs Linux runner containers only"),
    (
        &["--help", "-h", "--version"],
        "container run would print it and start nothing",
    ),
    (
        &["--"],
        "it would turn kinhin's own arguments into the container's command",
    ),
];

/// Checks the flags at `key`. Each is one argument, which no shell reads.
pub(crate) fn check(flags: &[String], key: &str) -> Result<()> {
    if let Some(index) = flags.iter().position(String::is_empty) {
        invalid!("{key}[{index}] must not be empty");
    }
    if let Some(index) = flags.iter().position(|flag| flag.contains(is_control)) {
        invalid!("{key}[{index}] must not contain control characters (newlines, tabs)");
    }
    // A value here would be read as the image.
    if let Some(first) = flags.first().filter(|first| !first.starts_with('-')) {
        invalid!(
            "{key} must start with an option such as \"--shm-size\", not \"{first}\" (give each flag and each value as \
             its own list element)"
        );
    }
    if let Some((spelling, reason)) = flags.iter().find_map(|flag| managed_option(flag)) {
        invalid!("{key} must not set {spelling}: {reason}");
    }
    Ok(())
}

/// Control characters and the invisible ones that only change how the text around them is shown.
fn is_control(character: char) -> bool {
    character.is_control()
        || matches!(character, '\u{ad}' | '\u{600}'..='\u{605}' | '\u{61c}' | '\u{6dd}' | '\u{70f}' | '\u{180e}'
            | '\u{200b}'..='\u{200f}' | '\u{202a}'..='\u{202e}' | '\u{2060}'..='\u{2064}' | '\u{2066}'..='\u{206f}'
            | '\u{e0001}' | '\u{e0020}'..='\u{e007f}' | '\u{feff}' | '\u{fff9}'..='\u{fffb}')
}

/// The option of [`MANAGED`] that `argument` sets, and why it may not. Short options can be written together, and with
/// their value: `-dt` is `-d -t`, and `-c2` is `-c 2`.
fn managed_option(argument: &str) -> Option<(String, &'static str)> {
    let find = |spelling: String| {
        let managed = MANAGED
            .iter()
            .find(|(spellings, _)| spellings.contains(&spelling.as_str()));
        managed.map(|(_, reason)| (spelling, *reason))
    };
    if argument.starts_with("--") {
        let name = argument.split_once('=').map_or(argument, |(name, _)| name);
        return find(name.to_owned());
    }
    let letters = argument
        .strip_prefix('-')?
        .chars()
        .take_while(|letter| letter.is_alphabetic());
    letters.map(|letter| format!("-{letter}")).find_map(find)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn check_flags(flags: &[&str]) -> Result<(), String> {
        let flags: Vec<String> = flags.iter().map(|flag| (*flag).to_owned()).collect();
        check(&flags, "container.flags").map_err(|error| error.to_string())
    }

    use std::result::Result;

    // Ports ContainerDockerFlagsConfigTests.testRunFlagsParseAndStayInOrder.
    #[test]
    fn options_kinhin_does_not_set_are_passed_on() {
        for flags in [
            &[][..],
            &["--shm-size", "1g", "-e", "A=b c", "--dns=1.1.1.1"],
            &["-t", "--cpuset", "0"],
            // A value is no option, whatever it reads like.
            &["--label", "name"],
        ] {
            assert_eq!(check_flags(flags), Ok(()), "{flags:?}");
        }
    }

    // CharacterSet.controlCharacters, which Swift checks with, has these too.
    #[test]
    fn invisible_characters_are_refused() {
        for character in [
            '\u{1}',
            '\u{7f}',
            '\u{85}',
            '\u{ad}',
            '\u{600}',
            '\u{605}',
            '\u{61c}',
            '\u{6dd}',
            '\u{70f}',
            '\u{180e}',
            '\u{200b}',
            '\u{200f}',
            '\u{202a}',
            '\u{202e}',
            '\u{2060}',
            '\u{2064}',
            '\u{2066}',
            '\u{206f}',
            '\u{e0001}',
            '\u{e0020}',
            '\u{e007f}',
            '\u{feff}',
            '\u{fff9}',
            '\u{fffb}',
        ] {
            let error = "config: container.flags[1] must not contain control characters (newlines, tabs)";
            assert_eq!(
                check_flags(&["-e", &format!("a{character}b")]),
                Err(error.to_owned()),
                "{character:?}"
            );
        }
        assert_eq!(check_flags(&["-e", "A=\u{e9}\u{2014}\u{1f600}"]), Ok(()));
    }

    // Ports the refusals of ContainerDockerFlagsConfigTests.
    #[test]
    fn a_flag_kinhin_sets_is_refused_in_every_spelling() {
        for (flags, expected) in [
            (
                &["--cpus", "2"][..],
                "container.flags must not set --cpus: kinhin sets it from cpus",
            ),
            (
                &["--cpus=2"],
                "container.flags must not set --cpus: kinhin sets it from cpus",
            ),
            (&["-c2"], "container.flags must not set -c: kinhin sets it from cpus"),
            (
                &["-t", "-itd"],
                "container.flags must not set -d: kinhin already starts each runner container detached",
            ),
            (
                &["--"],
                "container.flags must not set --: it would turn kinhin's own arguments into the container's command",
            ),
            (&["-t", ""], "container.flags[1] must not be empty"),
            (
                &["-e", "a\nb"],
                "container.flags[1] must not contain control characters (newlines, tabs)",
            ),
            (
                &["-e", "a\u{200b}b"],
                "container.flags[1] must not contain control characters (newlines, tabs)",
            ),
            (
                &["image"],
                "container.flags must start with an option such as \"--shm-size\", not \"image\" (give each flag and \
                 each value as its own list element)",
            ),
        ] {
            assert_eq!(check_flags(flags), Err(format!("config: {expected}")), "{flags:?}");
        }
    }
}
