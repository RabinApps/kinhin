//! The tracks that a project keeps, each with a file that says where it is from and what its licence is.
//! `MusicLibrary.swift`.

use std::fmt::Write;
use std::path::PathBuf;

use reqwest::Url;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

use super::super::{Repository, VideoError};
use super::download::LARGEST_TRACK;
use super::{MusicError, MusicTrack};

/// Where they are.
pub(super) const FOLDER: &str = ".kinhin/videos/music";
/// What the video tool can mix.
const AUDIO: [&str; 5] = ["mp3", "m4a", "wav", "flac", "ogg"];
/// How long a name may be, without what tells two of them apart.
const LONGEST_NAME: usize = 48;
/// How many tracks may have the same title.
const MOST_ALIKE: usize = 1000;
/// Windows has devices with these names, whatever the name of a file ends in.
const DEVICES: [&str; 6] = ["con", "prn", "aux", "nul", "com", "lpt"];

/// Where a track is from.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MusicSource {
    /// The name of its file.
    pub file: String,
    /// Its title.
    pub title: String,
    /// Who made it.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub creator: Option<String>,
    /// The code of its licence.
    pub license: String,
    /// The text of that.
    #[serde(rename = "licenseURL", skip_serializing_if = "Option::is_none")]
    pub license_url: Option<String>,
    /// Who published it.
    pub source: String,
    /// The page with its terms.
    #[serde(rename = "landingURL", skip_serializing_if = "Option::is_none")]
    pub landing_url: Option<String>,
    /// Its id in Openverse.
    #[serde(rename = "openverseID")]
    pub openverse_id: String,
    /// The digest of the file.
    pub sha256: String,
    /// The line that has to be shown with the video, if its licence asks for one.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub credit: Option<String>,
}

/// A track that was saved.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct SavedTrack {
    /// The audio.
    pub file: PathBuf,
    /// The file that says where it is from.
    pub source: PathBuf,
}

/// Whether the video tool can mix files of this `kind`.
pub(super) fn is_audio(kind: &str) -> bool {
    AUDIO.iter().any(|known| kind.eq_ignore_ascii_case(known))
}

/// The address of a track's file and what its name should end in, before anything is asked for it.
pub(super) fn file_of(track: &MusicTrack) -> Result<(&str, String), MusicError> {
    let refused = |why: String| Err(MusicError::DownloadRefused(why));
    let Some(address) = &track.file_url else {
        return refused("its link is not https".to_owned());
    };
    let megabyte = 1024 * 1024;
    let is_large = |size: &u64| usize::try_from(*size).map_or(true, |size| size > LARGEST_TRACK);
    if let Some(size) = track.file_size.filter(is_large) {
        let (size, limit) = (size / megabyte, LARGEST_TRACK / (1024 * 1024));
        return refused(format!("it is {size} MB; the limit is {limit} MB"));
    }
    let path = Url::parse(address).map(|url| url.path().to_owned()).unwrap_or_default();
    let of_path = path
        .rsplit_once('.')
        .map(|(_, kind)| kind)
        .filter(|kind| !kind.contains('/'));
    let kinds = [track.file_type.as_deref(), of_path];
    let mut kinds = kinds.into_iter().flatten().map(str::to_lowercase);
    let first = kinds.next().unwrap_or_default();
    let kind = [first.clone()].into_iter().chain(kinds).find(|kind| is_audio(kind));
    match kind {
        Some(kind) => Ok((address, kind)),
        None => refused(format!("its format ({first}) is not mp3, m4a, wav, flac or ogg")),
    }
}

/// Saves `audio`, a file of this `kind`, under a name that is free, and where it is from beside it.
pub(super) fn save(
    repository: &Repository,
    track: &MusicTrack,
    kind: &str,
    audio: &[u8],
) -> Result<SavedTrack, VideoError> {
    let slug = slug(&track.title);
    for number in 1..=MOST_ALIKE {
        let name = if number == 1 {
            slug.clone()
        } else {
            format!("{slug}-{number}")
        };
        let at = |kind: &str| repository.at(&format!("{FOLDER}/{name}.{kind}"));
        let (file, source) = (at(kind), at("json"));
        if repository.exists(&source) {
            continue;
        }
        match repository.write_new(&file, audio) {
            Err(VideoError::AlreadyExists(_)) => continue,
            written => written?,
        }
        let text = describe(track, format!("{name}.{kind}"), audio);
        repository.write_new(&source, text.as_bytes())?;
        return Ok(SavedTrack { file, source });
    }
    let why = "could not find a free file name".to_owned();
    Err(MusicError::DownloadRefused(why).into())
}

fn describe(track: &MusicTrack, file: String, audio: &[u8]) -> String {
    let source = MusicSource {
        file,
        title: track.title.clone(),
        creator: track.creator.clone(),
        license: track.license.clone(),
        license_url: track.license_url.clone(),
        source: track.source.clone(),
        landing_url: track.landing_url.clone(),
        openverse_id: track.id.clone(),
        sha256: digest(audio),
        credit: track.credit(),
    };
    // The keys of a value are in order. Making one of texts cannot fail.
    let document = serde_json::to_value(source).unwrap_or_default();
    format!("{document:#}\n")
}

fn digest(audio: &[u8]) -> String {
    let mut text = String::new();
    for byte in Sha256::digest(audio) {
        // Writing to a string cannot fail.
        let _ = write!(text, "{byte:02x}");
    }
    text
}

/// A name for a file from a title that anybody may have written: `Calm Piano (loop) #2` becomes `calm-piano-loop-2`.
pub(super) fn slug(title: &str) -> String {
    let lower = title.to_lowercase();
    // Some titles are the name of a file.
    let stem = lower.rsplit_once('.').filter(|(_, kind)| is_audio(kind));
    let title = stem.map_or(&*lower, |(stem, _)| stem);
    let words = title.split(|letter: char| !letter.is_ascii_alphanumeric());
    let name = words.filter(|word| !word.is_empty()).collect::<Vec<_>>().join("-");
    let name: String = name.chars().take(LONGEST_NAME).collect();
    let name = name.trim_end_matches('-');
    let device = name.trim_end_matches(|letter: char| letter.is_ascii_digit());
    if name.is_empty() {
        "track".to_owned()
    } else if DEVICES.contains(&device) {
        format!("track-{name}")
    } else {
        name.to_owned()
    }
}

/// The tracks that the project keeps, by what the files beside them say. One that says nothing sensible is left out.
pub(super) fn saved(repository: &Repository) -> Vec<MusicSource> {
    let files = repository.entries(&repository.at(FOLDER)).into_iter();
    let files = files.filter(|(path, _)| path.extension().is_some_and(|kind| kind == "json"));
    let sources = files.filter_map(|(path, _)| serde_json::from_str(&repository.read(&path).ok()?).ok());
    let mut sources: Vec<MusicSource> = sources.collect();
    sources.sort_by(|one, other| one.file.cmp(&other.file));
    sources
}

#[cfg(test)]
mod tests {
    use std::{fs, io};

    use kinhin_testkit::os::Call;

    use super::super::super::projects::tests::Rig;
    use super::super::track::tests::track;
    use super::*;

    /// `VideoMusicTests.testSlugsAreSafeAndDropAFileExtensionFromTheTitle`
    #[test]
    fn a_title_becomes_a_name_that_leads_nowhere() {
        for (title, name) in [
            ("Calm Piano (loop) #2", "calm-piano-loop-2"),
            ("Lofi Jazz Organ Loop 95 BPM.wav", "lofi-jazz-organ-loop-95-bpm"),
            ("../../etc/passwd", "etc-passwd"),
            ("v1.5", "v1-5"),
            ("日本語", "track"),
            ("NUL", "track-nul"),
            ("com1.mp3", "track-com1"),
            ("context", "context"),
        ] {
            assert_eq!(slug(title), name);
        }
        assert_eq!(slug(&"a".repeat(200)).len(), LONGEST_NAME);
        assert_eq!(
            slug(&format!("{} b", "a".repeat(LONGEST_NAME - 1))).len(),
            LONGEST_NAME - 1
        );
    }

    /// `VideoMusicTests.testDownloadsThatAreNotSafeAreRefused`
    #[test]
    fn a_file_that_no_video_can_use_is_refused_before_it_is_asked_for() {
        let of = |url: Option<&str>, kind: Option<&str>, size: u64| {
            let mut track = track("cc0");
            track.file_url = url.map(str::to_owned);
            track.file_type = kind.map(str::to_owned);
            track.file_size = Some(size);
            file_of(&track).map(|(_, kind)| kind).map_err(|error| error.to_string())
        };
        let start = "did not download the track: ";
        let link = Some("https://a.example/v1.2/a.OGG?x=y.mp3");
        assert_eq!(of(link, Some("MP3"), 50 << 20), Ok("mp3".to_owned()));
        assert_eq!(of(link, None, 1), Ok("ogg".to_owned()));
        assert_eq!(of(link, Some("odd"), 1), Ok("ogg".to_owned()));
        assert_eq!(of(None, None, 1), Err(format!("{start}its link is not https")));
        let large = format!("{start}it is 51 MB; the limit is 50 MB");
        assert_eq!(of(link, None, 51 << 20), Err(large));
        let format = |kind| Err(format!("{start}its format ({kind}) is not mp3, m4a, wav, flac or ogg"));
        assert_eq!(of(Some("https://a.example/a.exe"), None, 1), format("exe"));
        assert_eq!(of(Some("https://a.example/v1.2/a"), Some("ogx"), 1), format("ogx"));
        assert_eq!(of(Some("no link"), None, 1), format(""));
    }

    /// `VideoMusicTests.testTwoTracksWithTheSameTitleGetDifferentFiles`
    #[test]
    fn each_track_gets_a_file_of_its_own_and_says_where_it_is_from() {
        let rig = Rig::new();
        let mut one = track("by");
        one.attribution = Some("\"Lofi/Loop\" by A".to_owned());
        rig.write(".kinhin/videos/music/lofi-loop-2.json", "no source");
        rig.write(".kinhin/videos/music/lofi-loop-3.mp3", "");
        rig.write(".kinhin/videos/music/folder.json/x", "");
        let names: Vec<_> = (0..2)
            .map(|_| save(&rig.repository, &one, "mp3", b"abc").unwrap())
            .map(|saved| rig.repository.relative(&saved.file))
            .collect();
        assert_eq!(
            names,
            [
                ".kinhin/videos/music/lofi-loop.mp3",
                ".kinhin/videos/music/lofi-loop-4.mp3"
            ]
        );
        assert_eq!(fs::read(rig.repository.at(&names[1])).unwrap(), b"abc");
        assert_eq!(
            rig.text(".kinhin/videos/music/lofi-loop.json"),
            "{\n  \"credit\": \"\\\"Lofi/Loop\\\" by A\",\n  \"file\": \"lofi-loop.mp3\",\n  \"license\": \"by\",\n  \
             \"openverseID\": \"2f5d351d-a1de-41d9-ba70-c73ba285c875\",\n  \"sha256\": \
             \"ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad\",\n  \"source\": \"freesound\",\n  \
             \"title\": \"Lofi Loop\"\n}\n"
        );
        let files: Vec<_> = saved(&rig.repository).into_iter().map(|source| source.file).collect();
        assert_eq!(files, ["lofi-loop-4.mp3", "lofi-loop.mp3"]);
        for nth in [1, 2] {
            rig.os.fail(Call::Open, nth, io::ErrorKind::PermissionDenied);
            assert!(save(&rig.repository, &one, "mp3", b"abc").is_err());
        }
    }

    #[test]
    fn a_thousand_tracks_with_one_title_are_enough() {
        let rig = Rig::new();
        rig.write(".kinhin/videos/music/lofi-loop.json", "");
        for number in 2..=MOST_ALIKE {
            fs::write(rig.repository.at(&format!("{FOLDER}/lofi-loop-{number}.json")), "").unwrap();
        }
        let refused = save(&rig.repository, &track("cc0"), "mp3", b"")
            .unwrap_err()
            .to_string();
        assert!(refused.ends_with("could not find a free file name"), "{refused}");
    }
}
