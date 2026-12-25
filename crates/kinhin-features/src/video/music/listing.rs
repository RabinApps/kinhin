//! What each video of a project plays, and which of its tracks no video uses. `VideoMusicService.list` in Swift.

use serde::Serialize;

use super::super::Repository;
use super::MusicSource;
use super::config::{Music, music_of};
use super::library::{FOLDER, saved};
use super::track::short_number;

/// What a video plays.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct MusicUse {
    /// The name of the video.
    pub video: String,
    /// The track, `off`, or `none` when its file does not say.
    pub track: String,
    /// How loud.
    #[serde(serialize_with = "short_number::serialize", skip_serializing_if = "Option::is_none")]
    pub volume: Option<f64>,
}

/// A track that the project keeps.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SavedMusic {
    /// The track.
    pub track: MusicSource,
    /// The videos that play it.
    pub used_by: Vec<String>,
}

/// The music of a project.
#[derive(Clone, Debug, PartialEq, Serialize)]
pub struct MusicListing {
    /// What each video plays.
    pub videos: Vec<MusicUse>,
    /// The tracks that it keeps.
    pub saved: Vec<SavedMusic>,
}

/// Looks at the videos and the tracks of a project. A video whose file cannot be read plays `none` here: its build says what
/// is wrong with it.
#[must_use]
pub fn list_music(repository: &Repository) -> MusicListing {
    let videos: Vec<_> = repository
        .videos()
        .into_iter()
        .map(|name| used_by(repository, name))
        .collect();
    let saved = saved(repository).into_iter().map(|track| {
        let path = format!("{FOLDER}/{}", track.file);
        let users = videos.iter().filter(|video: &&MusicUse| video.track == path);
        SavedMusic {
            used_by: users.map(|video| video.video.clone()).collect(),
            track,
        }
    });
    let saved = saved.collect();
    MusicListing { videos, saved }
}

fn used_by(repository: &Repository, video: String) -> MusicUse {
    let text = repository
        .config_of(&video)
        .and_then(|file| repository.read(&file).ok());
    let Music { is_off, track, volume } = text.and_then(|text| music_of(&text)).unwrap_or_default();
    let nothing = if is_off { "off" } else { "none" };
    MusicUse {
        video,
        track: track.filter(|_| !is_off).unwrap_or_else(|| nothing.to_owned()),
        volume,
    }
}

#[cfg(test)]
mod tests {
    use serde_json::json;

    use super::super::super::projects::tests::Rig;
    use super::super::library::save;
    use super::super::track::tests::track;
    use super::*;

    /// `VideoMusicTests.testAnUnusedTrackIsReportedAsUnused`
    #[test]
    fn it_says_what_plays_where_and_what_nowhere() {
        let rig = Rig::new();
        for _ in 0..2 {
            save(&rig.repository, &track("cc0"), "mp3", b"abc").unwrap();
        }
        for (video, text) in [
            ("a", "music: {track: .kinhin/videos/music/lofi-loop.mp3, volume: 1}"),
            ("b", "music: {track: x, enabled: false}"),
            ("c", "name: x"),
            ("d", "a: ["),
        ] {
            rig.write(&format!(".kinhin/videos/{video}.yml"), text);
        }
        let listing = serde_json::to_value(list_music(&rig.repository)).unwrap();
        assert_eq!(
            listing["videos"],
            json!([
                {"video": "a", "track": ".kinhin/videos/music/lofi-loop.mp3", "volume": 1},
                {"video": "b", "track": "off"},
                {"video": "c", "track": "none"},
                {"video": "d", "track": "none"},
            ])
        );
        let saved = &listing["saved"];
        assert_eq!((&saved[0]["usedBy"], &saved[1]["usedBy"]), (&json!([]), &json!(["a"])));
        assert_eq!(saved[1]["track"]["title"], "Lofi Loop");
    }
}
