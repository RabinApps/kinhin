//! Values as words of a shell command.

/// `value` as one single-quoted word: whatever it holds, a shell reads it back unchanged. Not enough inside double
/// quotes, where single quotes protect nothing.
#[must_use]
pub fn shell_quote(value: &str) -> String {
    format!("'{}'", value.replace('\'', r"'\''"))
}

/// `value` as one single-quoted word for `PowerShell`, which also takes the typographic quotes for one.
pub(crate) fn powershell_quote(value: &str) -> String {
    let mut word = String::from("'");
    for character in value.chars() {
        word.push(character);
        if matches!(character, '\'' | '\u{2018}'..='\u{201b}') {
            word.push(character);
        }
    }
    word + "'"
}

/// `values` as the arguments of a Windows program, which gets one text and takes it apart itself: there a quotation mark has
/// a backslash before it, and the backslashes before one are doubled.
pub(crate) fn windows_arguments(values: &[&str]) -> String {
    let words = values.iter().map(|value| {
        let (mut word, mut backslashes) = (String::from("\""), String::new());
        for character in value.chars() {
            if character == '\\' {
                backslashes.push(character);
                continue;
            }
            word += &backslashes;
            if character == '"' {
                word += &backslashes;
                word.push('\\');
            }
            backslashes.clear();
            word.push(character);
        }
        word + &backslashes.repeat(2) + "\""
    });
    words.collect::<Vec<_>>().join(" ")
}

/// The path of a file in a guest as one word. One that begins with `~/` is in the home directory of the script's user: a
/// shell takes a quoted `~` for a name.
pub(crate) fn path_word(path: &str) -> String {
    path.strip_prefix("~/")
        .map_or_else(|| shell_quote(path), |rest| format!("\"$HOME\"/{}", shell_quote(rest)))
}

/// One word of a command kinhin prints for someone to run: `value` as it is when the shell takes it literally, else
/// quoted. A workflow or file name comes from the repository, so printed bare, `CI$(…)` would run with the command.
#[must_use]
pub fn shell_word(value: &str) -> String {
    let is_plain = |byte: u8| byte.is_ascii_alphanumeric() || b"_-./@:+,".contains(&byte);
    if !value.is_empty() && value.bytes().all(is_plain) {
        value.to_owned()
    } else {
        shell_quote(value)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // ShellWordTests.testOrdinaryNamesAndPathsAreLeftAlone
    #[test]
    fn ordinary_names_and_paths_are_left_alone() {
        for word in [
            "CI",
            "acme/widgets@CI",
            "/Volumes/Storage",
            ".github/workflows/ci-2.yml",
            "a:b+c,d_e",
        ] {
            assert_eq!(shell_word(word), word);
        }
        for (value, word) in [
            ("", "''"),
            ("Build and Test", "'Build and Test'"),
            ("~", "'~'"),
            ("é", "'é'"),
            ("it's", r"'it'\''s'"),
        ] {
            assert_eq!(shell_word(value), word);
        }
    }

    #[test]
    fn powershell_reads_every_kind_of_single_quote_back() {
        assert_eq!(powershell_quote("a $(b) `c \"d\""), "'a $(b) `c \"d\"'");
        assert_eq!(powershell_quote("it's"), "'it''s'");
        assert_eq!(
            powershell_quote("\u{2018}\u{2019}\u{201a}\u{201b}\u{201c}"),
            "'\u{2018}\u{2018}\u{2019}\u{2019}\u{201a}\u{201a}\u{201b}\u{201b}\u{201c}'"
        );
    }

    #[test]
    fn a_windows_program_reads_its_arguments_back() {
        for (value, word) in [
            ("a b", r#""a b""#),
            ("", r#""""#),
            (r"C:\a\", r#""C:\a\\""#),
            (r#"say "hi""#, r#""say \"hi\"""#),
            (r#"\\"x"#, r#""\\\\\"x""#),
        ] {
            assert_eq!(windows_arguments(&[value]), word, "{value}");
        }
        assert_eq!(windows_arguments(&["a", "b"]), r#""a" "b""#);
    }

    #[test]
    fn a_quote_is_escaped_whatever_follows_it() {
        // A quote and a combining accent are one character to a reader, and two to a shell.
        assert_eq!(shell_quote("'\u{301}"), "''\\''\u{301}'");
        assert_eq!(shell_quote("''"), r"''\'''\'''");
    }
}
