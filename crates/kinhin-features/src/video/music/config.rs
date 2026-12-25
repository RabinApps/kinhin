//! The `music:` of a video's file. `VideoConfigEditor.swift`.
//!
//! It is changed as text, so that the order, the comments and everything else stay as the user wrote them. The result is
//! read again before anybody writes it: a file that this does not understand is left alone.

use std::fmt::Write;

use crate::workflow::yaml::{Node, parse};

/// The lines that set the music of a video.
pub(super) fn music_block(track: &str, volume: Option<f64>, credit: Option<&str>) -> Vec<String> {
    let mut block = vec!["music:".to_owned(), format!("  track: {}", quoted(track))];
    block.extend(volume.map(|volume| format!("  volume: {volume}")));
    block.extend(credit.map(|credit| format!("  credit: {}", quoted(credit))));
    block
}

/// `text` with `block` as its music: in the place of what it had, or before its scenes, or at its end. `None` when the
/// result would not say that `track` plays.
pub(super) fn with_music(text: &str, block: &[String], track: &str) -> Option<String> {
    let changed = replaced(text, block);
    let is_right = music_of(&changed).is_some_and(|music| music.track.as_deref() == Some(track));
    is_right.then_some(changed)
}

fn replaced(text: &str, block: &[String]) -> String {
    let line_break = if text.contains("\r\n") { "\r\n" } else { "\n" };
    let mut lines: Vec<&str> = text.split(line_break).collect();
    let ends_with_break = lines.last() == Some(&"");
    if ends_with_break {
        lines.pop();
    }
    let block = block.iter().map(String::as_str);
    let position = |key: &str| lines.iter().position(|line| is_key(line, key));
    let music = position("music");
    if let Some(start) = music {
        let inside = lines.iter().skip(start + 1).take_while(|line| is_inside(line));
        let inside: Vec<_> = inside.collect();
        // Empty lines at the end belong to what comes after it.
        let blank = inside.iter().rev().take_while(|line| line.trim().is_empty()).count();
        let end = start + 1 + inside.len() - blank;
        lines.splice(start..end, block);
    } else {
        let scenes = position("scenes").unwrap_or(lines.len());
        // The comments right above the scenes are about them.
        let comments = lines.iter().take(scenes).rev().take_while(|line| line.starts_with('#'));
        let start = if scenes < lines.len() {
            scenes - comments.count()
        } else {
            scenes
        };
        lines.splice(start..start, block);
    }
    let mut changed = lines.join(line_break);
    if ends_with_break || music.is_none() {
        changed.push_str(line_break);
    }
    changed
}

/// Whether `line` starts the entry `key` of the whole file.
fn is_key(line: &str, key: &str) -> bool {
    let rest = line.strip_prefix(key);
    rest.is_some_and(|rest| rest.trim_start_matches([' ', '\t']).starts_with(':'))
}

/// Whether a line goes on with the entry above it. A comment at the margin does not.
fn is_inside(line: &str) -> bool {
    line.is_empty() || line.starts_with([' ', '\t'])
}

/// `text` in the double quotes of YAML and JSON, whatever is in it.
pub(in crate::video) fn quoted(text: &str) -> String {
    let mut quoted = String::from("\"");
    for letter in text.chars() {
        // Writing to a string cannot fail.
        let _ = match letter {
            '\\' => quoted.write_str("\\\\"),
            '"' => quoted.write_str("\\\""),
            '\n' => quoted.write_str("\\n"),
            '\t' => quoted.write_str("\\t"),
            // YAML ends a line at some of them, and does not allow the others.
            '\u{2028}' | '\u{2029}' | '\u{feff}' => write!(quoted, "\\u{:04x}", u32::from(letter)),
            letter if letter.is_control() => write!(quoted, "\\u{:04x}", u32::from(letter)),
            letter => quoted.write_char(letter),
        };
    }
    quoted.push('"');
    quoted
}

/// What a video plays.
#[derive(Clone, Debug, Default, PartialEq)]
pub(super) struct Music {
    /// Nothing at all, whatever its adapter would play.
    pub(super) is_off: bool,
    pub(super) track: Option<String>,
    pub(super) volume: Option<f64>,
}

/// What the file `text` says about music, in YAML or JSON. `None` when it is no such file.
pub(super) fn music_of(text: &str) -> Option<Music> {
    let root = parse(text).ok()??;
    Some(root.child("music").map(read).unwrap_or_default())
}

fn read(music: &Node) -> Music {
    if let Some(name) = music.text() {
        return match switch(name) {
            Some(is_on) => Music {
                is_off: !is_on,
                ..Music::default()
            },
            None => Music {
                track: Some(name.to_owned()).filter(|name| !matches!(&**name, "" | "~" | "null")),
                ..Music::default()
            },
        };
    }
    Music {
        is_off: music.text_of("enabled").and_then(switch) == Some(false),
        track: music.text_of("track").map(str::to_owned),
        volume: music.text_of("volume").and_then(|volume| volume.parse().ok()),
    }
}

/// What YAML reads as yes or no.
fn switch(text: &str) -> Option<bool> {
    match &*text.to_lowercase() {
        "true" | "yes" | "on" => Some(true),
        "false" | "no" | "off" => Some(false),
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn set(text: &str) -> String {
        with_music(text, &music_block("t", None, None), "t").unwrap()
    }

    /// `VideoMusicTests.testSetMusicReplacesEveryShapeInPlace`
    #[test]
    fn music_of_any_shape_is_replaced_where_it_is() {
        for (before, after) in [
            ("a: 1\nmusic: false\nb: 2\n", "a: 1\nmusic:\n  track: \"t\"\nb: 2\n"),
            ("a: 1\nmusic : name\nb: 2", "a: 1\nmusic:\n  track: \"t\"\nb: 2"),
            (
                "a: 1\nmusic: { track: x, volume: 1 }   # old\nb: 2\n",
                "a: 1\nmusic:\n  track: \"t\"\nb: 2\n",
            ),
            (
                "a: 1\nmusic:\n  track: x\n\n  volume: 0.5\n\n# next\nb: 2\n",
                "a: 1\nmusic:\n  track: \"t\"\n\n# next\nb: 2\n",
            ),
            ("music:\n  track: x\n", "music:\n  track: \"t\"\n"),
        ] {
            assert_eq!(set(before), after);
        }
    }

    /// `VideoMusicTests.testSetMusicInsertsBeforeScenesOrAtTheEnd`,
    /// `testSetMusicInsertsAboveTheCommentsThatIntroduceScenes` and `testAKeyThatOnlyStartsWithMusicIsNotTheMusicKey`
    #[test]
    fn new_music_goes_before_the_scenes_and_what_is_said_about_them() {
        for (before, after) in [
            (
                "name: x\n# the story\nscenes:\n  - id: a\n",
                "name: x\nmusic:\n  track: \"t\"\n# the story\nscenes:\n  - id: a\n",
            ),
            ("name: x", "name: x\nmusic:\n  track: \"t\"\n"),
            ("name: x\n# end\n", "name: x\n# end\nmusic:\n  track: \"t\"\n"),
            ("", "music:\n  track: \"t\"\n"),
            (
                "musical: 1\nmusic_x: 2\nscenes: []\n",
                "musical: 1\nmusic_x: 2\nmusic:\n  track: \"t\"\nscenes: []\n",
            ),
        ] {
            assert_eq!(set(before), after);
        }
    }

    /// `VideoMusicTests.testSetMusicKeepsWindowsLineEndingsAndQuotesTheCredit`
    #[test]
    fn lines_end_as_they_did_and_texts_are_quoted() {
        let block = music_block("a b", Some(1.0), Some("\"T\" by \"A\" \\ ok"));
        let text = with_music("name: x\r\nmusic: false\r\nscenes: []\r\n", &block, "a b").unwrap();
        assert_eq!(
            text,
            "name: x\r\nmusic:\r\n  track: \"a b\"\r\n  volume: 1\r\n  credit: \"\\\"T\\\" by \\\"A\\\" \\\\ \
             ok\"\r\nscenes: []\r\n"
        );
        let odd = "a\r\n\t\u{7}\u{85}\u{2028}\u{feff}é";
        assert_eq!(quoted(odd), "\"a\\u000d\\n\\t\\u0007\\u0085\\u2028\\ufeffé\"");
        assert_eq!(serde_json::from_str::<String>(&quoted(odd)).unwrap(), odd);
        let block = music_block(odd, None, None);
        assert!(with_music("name: x\n", &block, odd).is_some());
    }

    #[test]
    fn a_file_that_it_does_not_understand_is_left_alone() {
        for text in [
            // Its last line would be left over.
            "music: {\n  track: x\n}\nscenes: []\n",
            "name: \"open\nscenes: []\n",
            "{\"name\": \"x\"}\n",
        ] {
            assert_eq!(with_music(text, &music_block("t", None, None), "t"), None, "{text}");
        }
    }

    /// `VideoMusicTests.testDescribeReadsEveryShapeOfTheMusicSetting`
    #[test]
    fn music_is_read_in_every_shape() {
        let read = |text: &str| {
            let Music { is_off, track, volume } = music_of(text).unwrap();
            (is_off, track.unwrap_or_default(), volume)
        };
        let t = "t".to_owned();
        for (text, expected) in [
            ("name: x", (false, String::new(), None)),
            ("music:", (false, String::new(), None)),
            ("music: false", (true, String::new(), None)),
            ("music: true", (false, String::new(), None)),
            ("music: t", (false, t.clone(), None)),
            ("music: {track: t, volume: 1}", (false, t.clone(), Some(1.0))),
            ("music: {track: t, enabled: false}", (true, t.clone(), None)),
            (
                "{\"music\": {\"track\": \"t\", \"volume\": 0.5}}",
                (false, t, Some(0.5)),
            ),
            ("music: [a]", (false, String::new(), None)),
        ] {
            assert_eq!(read(text), expected, "{text}");
        }
        assert!(music_of("a: [").is_none() && music_of("").is_none());
    }
}
