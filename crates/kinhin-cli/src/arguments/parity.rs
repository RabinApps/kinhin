//! The commands and flags of Swift that this command line has to have too.

use std::collections::BTreeSet;

use clap::{ArgAction, Command, CommandFactory as _};

use super::Arguments;

/// The table of Swift, one command on each line.
const SWIFT: &str = include_str!("swift-commands.txt");

/// What is left out or different on purpose. `08-cli.md` has the same list, with the reasons.
const EXCEPTIONS: &[&str] = &[
    "auth add --token=",
    "auth set --token=",
    // `parse` reads these.
    "help",
    "keychain-verify (--keychain-verify)",
    // The root has these two.
    "version (--version)",
    "version (-v)",
    "image prepare --runner-version=",
    "sandbox install --verify",
    "sandbox setup --verify",
    "task set-secret --from-file=",
    "update --force",
    "update --version=",
];

/// Says for each command and flag of Swift that is not the same here what it lacks.
fn differences(line: &str, root: &Command) -> Vec<String> {
    let (names, flags) = line.split_once(':').unwrap();
    let (path, others) = names.split_once(" (").unwrap_or((names, ""));
    let found = path
        .split(' ')
        .try_fold(root, |command, name| command.find_subcommand(name));
    let Some(command) = found else {
        return vec![path.to_owned()];
    };
    let others = others.trim_end_matches(')').split(", ").filter(|name| !name.is_empty());
    let lacking = others.filter(|name| !command.get_all_aliases().any(|alias| alias == *name));
    let mut differences: Vec<_> = lacking.map(|name| format!("{path} ({name})")).collect();
    for flag in flags.split_whitespace() {
        differences.extend(lacks(command, flag).then(|| format!("{path} {flag}")));
    }
    differences
}

/// Whether `command` lacks `flag`, which is `--name`, `--name,-n`, `--name=` or `--name=?`.
fn lacks(command: &Command, flag: &str) -> bool {
    let (names, value) = flag
        .split_once('=')
        .map_or((flag, None), |(names, value)| (names, Some(value)));
    !command.get_arguments().any(|argument| {
        let has = |name: &str| match name.strip_prefix("--") {
            Some(long) => argument
                .get_long_and_visible_aliases()
                .is_some_and(|names| names.contains(&long)),
            None => name.chars().nth(1) == argument.get_short(),
        };
        let takes_one = matches!(argument.get_action(), ArgAction::Set | ArgAction::Append);
        let may_be_empty = argument.get_num_args().is_some_and(|count| count.min_values() == 0);
        names.split(',').all(has)
            && takes_one == value.is_some()
            && (!takes_one || may_be_empty == (value == Some("?")))
    })
}

#[test]
fn nothing_of_swift_is_lost_by_accident() {
    let mut root = Arguments::command();
    root.build();
    let lines = SWIFT.lines().filter(|line| !line.starts_with('#'));
    let differences: BTreeSet<_> = lines.flat_map(|line| differences(line, &root)).collect();
    let known: BTreeSet<_> = EXCEPTIONS.iter().map(|name| (*name).to_owned()).collect();
    let forgotten: Vec<_> = differences.difference(&known).collect();
    assert!(forgotten.is_empty(), "neither here nor an exception: {forgotten:#?}");
    let stale: Vec<_> = known.difference(&differences).collect();
    assert!(stale.is_empty(), "no exception any more: {stale:#?}");
}
