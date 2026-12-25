//! The tracks that a search found, one on each line with its number.

use std::time::Duration;

use kinhin_features::video::music::{MusicTrack, Origin, license_name};

pub(super) fn of(tracks: &[MusicTrack]) -> String {
    let head = ["#", "TITLE", "BY", "LENGTH", "SOURCE", "LICENSE"].map(str::to_owned);
    let rows = (1..).zip(tracks).map(|(number, track)| row(number, track));
    let lines: Vec<_> = [head].into_iter().chain(rows).map(|cells| line(&cells)).collect();
    lines.join("\n")
}

fn row(number: u32, track: &MusicTrack) -> [String; 6] {
    let source = match track.origin {
        Origin::BuiltIn => "built in",
        Origin::Openverse => &track.source,
    };
    [
        number.to_string(),
        clip(&track.title, 40),
        clip(track.creator.as_deref().unwrap_or_default(), 20),
        track.seconds.map(length).unwrap_or_default(),
        clip(source, 14),
        license_name(&track.license, None),
    ]
}

fn line([number, title, creator, length, source, license]: &[String; 6]) -> String {
    format!("{number:3}{title:42}{creator:22}{length:8}{source:16}{license}")
}

/// `text`, or its beginning and `…` when it has more than `width` letters.
fn clip(text: &str, width: usize) -> String {
    if text.chars().count() <= width {
        return text.to_owned();
    }
    let start: String = text.chars().take(width.saturating_sub(1)).collect();
    format!("{start}…")
}

fn length(seconds: f64) -> String {
    // Of a time that is none, such as a negative one, nothing is said.
    let time = Duration::try_from_secs_f64(seconds.round());
    time.map_or_else(
        |_| String::new(),
        |time| format!("{}:{:02}", time.as_secs() / 60, time.as_secs() % 60),
    )
}

#[cfg(test)]
mod tests {
    use super::*;

    /// `VideoMusicTests.testTheTable…`
    #[test]
    fn long_texts_are_cut_and_lengths_are_minutes() {
        assert_eq!(clip("abc", 3), "abc");
        assert_eq!(clip("äbcd", 3), "äb…");
        assert_eq!(length(61.4), "1:01");
        assert_eq!(length(3_599.6), "60:00");
        assert_eq!(length(-1.0), "");
    }
}
