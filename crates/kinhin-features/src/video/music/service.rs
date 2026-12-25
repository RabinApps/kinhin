//! Finds a track and puts it into a video. `VideoMusicService.swift`.

use std::path::PathBuf;
use std::sync::Arc;

use kinhin_core::os::Os;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use kinhin_core::state_file::read_bounded;

use super::super::{Repository, VideoError};
use super::config::{music_block, with_music};
use super::download::track_file;
use super::library::{FOLDER, file_of, is_audio, save};
use super::track::{built_in, built_in_matches, license_codes};
use super::{Lookup, MusicError, MusicTrack, Openverse, Origin, SavedTrack};

/// How many pages one search reads. Each one counts as a search for the library.
const MOST_PAGES: usize = 3;
/// The largest file with the last search that is read, in bytes.
const LARGEST_SEARCH: u64 = 1024 * 1024;

/// What to look for.
#[derive(Clone, Debug, PartialEq)]
pub struct MusicQuery {
    /// The words.
    pub words: String,
    /// The most tracks to find.
    pub limit: usize,
    /// The shortest track. Most very short ones are the sound of something.
    pub min_seconds: f64,
    /// The longest one.
    pub max_seconds: Option<f64>,
    /// Whether tracks that ask for a credit count.
    pub allow_attribution: bool,
}

impl MusicQuery {
    /// Up to ten tracks of 20 seconds or more that ask for nothing.
    #[must_use]
    pub fn new(words: &str) -> Self {
        Self {
            words: words.trim().to_owned(),
            limit: 10,
            min_seconds: 20.0,
            max_seconds: None,
            allow_attribution: false,
        }
    }

    fn fits(&self, track: &MusicTrack) -> bool {
        let is_long = track.seconds.is_some_and(|seconds| {
            let is_short_enough = self.max_seconds.is_none_or(|most| seconds <= most);
            seconds >= self.min_seconds && is_short_enough
        });
        is_long && track.file_type.as_deref().is_none_or(is_audio)
    }
}

/// What was found.
#[derive(Clone, Debug, PartialEq)]
pub struct MusicFound {
    /// The tracks, those of the image first.
    pub tracks: Vec<MusicTrack>,
    /// Why only those of the image are there.
    pub warning: Option<MusicError>,
}

/// Where a track goes.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct MusicPlace<'a> {
    /// The name of the video. It may be left out when there is only one.
    pub video: Option<&'a str>,
    /// Only saves the track, and changes no video.
    pub only_save: bool,
    /// How loud it plays.
    pub volume: Option<f64>,
    /// Whether it may be one that asks for a credit.
    pub allow_attribution: bool,
}

/// What happened to the file of the video.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ConfigEdit {
    /// It plays the track now.
    Done,
    /// It is JSON, which kinhin does not change.
    Json,
    /// kinhin does not understand it well enough to change it.
    Unclear,
}

/// A track that was added.
#[derive(Clone, Debug, PartialEq)]
pub struct Added {
    /// The track.
    pub track: MusicTrack,
    /// Its files in the project, unless it is in the image.
    pub saved: Option<SavedTrack>,
    /// The video, its file, and what happened to that. `None` when no video was asked for.
    pub video: Option<(String, PathBuf, ConfigEdit)>,
    /// The line that has to be shown with the video.
    pub credit: Option<String>,
    /// What the file of a video needs to play it.
    pub lines: String,
}

/// Finds and adds music.
pub struct MusicService {
    /// The library.
    pub openverse: Openverse,
    /// Finds the servers that tracks are on.
    pub lookup: Arc<dyn Lookup>,
}

impl MusicService {
    /// Looks for tracks in the image and in the library.
    ///
    /// # Errors
    ///
    /// When there are no words to look for, or the library does not answer and the image has nothing that fits.
    pub async fn search(&self, query: &MusicQuery) -> Result<MusicFound, MusicError> {
        if query.words.is_empty() {
            return Err(MusicError::EmptyQuery);
        }
        let mut tracks = built_in_matches(&query.words);
        let (has_some, mut warning) = (!tracks.is_empty(), None);
        match self.online(query, query.limit.saturating_sub(tracks.len())).await {
            Ok(found) => tracks.extend(found),
            Err(error) if has_some => warning = Some(error),
            Err(error) => return Err(error),
        }
        tracks.truncate(query.limit);
        Ok(MusicFound { tracks, warning })
    }

    /// Reads pages until `wanted` tracks fit.
    async fn online(&self, query: &MusicQuery, wanted: usize) -> Result<Vec<MusicTrack>, MusicError> {
        let licenses = license_codes(query.allow_attribution);
        let mut found: Vec<MusicTrack> = Vec::new();
        for page in 1..=MOST_PAGES {
            if found.len() >= wanted {
                break;
            }
            let Some(tracks) = self.openverse.search(&query.words, licenses, page).await? else {
                break;
            };
            for track in tracks {
                if query.fits(&track) && found.iter().all(|other| other.id != track.id) {
                    found.push(track);
                }
            }
        }
        Ok(found)
    }

    /// The track with this name in the image, or this id in the library.
    ///
    /// # Errors
    ///
    /// When there is none, or the library does not answer.
    pub async fn track(&self, id: &str) -> Result<MusicTrack, MusicError> {
        match built_in(id) {
            Some(track) => Ok(track),
            None => self.openverse.track(id).await,
        }
    }

    /// The audio of a track of the library, and what a file with it should end in.
    ///
    /// # Errors
    ///
    /// When it is too large, no audio, or from where kinhin downloads nothing.
    pub async fn audio(&self, track: &MusicTrack) -> Result<(Vec<u8>, String), MusicError> {
        let (address, kind) = file_of(track)?;
        let (stand_in, user_agent) = (self.openverse.stand_in(), &self.openverse.user_agent);
        let audio = track_file(address, stand_in, user_agent, &*self.lookup).await?;
        Ok((audio, kind))
    }

    /// Saves a track in the project, unless the image has it, and has a video play it. What can be wrong with the video is
    /// found out before anything is downloaded.
    ///
    /// # Errors
    ///
    /// When there is no such video, not everybody may use the track, or it cannot be saved.
    pub async fn add(
        &self,
        repository: &Repository,
        track: MusicTrack,
        place: MusicPlace<'_>,
    ) -> Result<Added, VideoError> {
        track.require_license(place.allow_attribution)?;
        let video = if place.only_save {
            None
        } else {
            let name = choose(repository, place.video)?;
            Some((repository.require_video(&name)?, name))
        };
        let (saved, played) = if track.origin == Origin::BuiltIn {
            (None, track.id.clone())
        } else {
            let (audio, kind) = self.audio(&track).await?;
            let saved = save(repository, &track, &kind, &audio)?;
            let name = saved.file.file_name().unwrap_or_default().to_string_lossy();
            let played = format!("{FOLDER}/{name}");
            (Some(saved), played)
        };
        let credit = track.credit();
        let block = music_block(&played, place.volume, credit.as_deref());
        let mut lines = block.join("\n");
        let video = match video {
            None => None,
            Some((file, name)) if has_json(&file) => {
                lines = json_lines(&played, place.volume, credit.as_deref());
                Some((name, file, ConfigEdit::Json))
            }
            Some((file, name)) => {
                let text = repository.read(&file)?;
                let edit = if let Some(text) = with_music(&text, &block, &played) {
                    repository.replace(&file, &text)?;
                    ConfigEdit::Done
                } else {
                    ConfigEdit::Unclear
                };
                Some((name, file, edit))
            }
        };
        Ok(Added {
            track,
            saved,
            video,
            credit,
            lines,
        })
    }
}

fn has_json(file: &std::path::Path) -> bool {
    file.extension().is_some_and(|extension| extension == "json")
}

/// The entry for a file in JSON.
fn json_lines(track: &str, volume: Option<f64>, credit: Option<&str>) -> String {
    let mut music = serde_json::Map::new();
    music.insert("track".to_owned(), track.into());
    music.extend(volume.map(|volume| ("volume".to_owned(), volume.into())));
    music.extend(credit.map(|credit| ("credit".to_owned(), credit.into())));
    format!("\"music\": {:#}", serde_json::Value::from(music))
}

/// The video that is meant: the one with the name, or the only one.
fn choose(repository: &Repository, asked: Option<&str>) -> Result<String, VideoError> {
    if let Some(name) = asked {
        return Ok(name.to_owned());
    }
    let mut all = repository.videos();
    match (all.pop(), all.is_empty()) {
        (None, _) => Err(MusicError::NoVideos.into()),
        (Some(only), true) => Ok(only),
        (Some(last), false) => {
            all.push(last);
            Err(MusicError::NeedsVideo(all).into())
        }
    }
}

/// What the last search in the terminal found, so that `add 3` can mean its third track.
pub struct LastSearch {
    /// The machine.
    pub os: Arc<dyn Os>,
    /// Where it is kept.
    pub file: PathBuf,
}

impl LastSearch {
    /// Keeps `tracks` instead of what was there.
    ///
    /// # Errors
    ///
    /// When the disk refuses.
    pub fn remember(&self, tracks: &[MusicTrack]) -> Result<(), kinhin_core::Error> {
        // Texts and numbers can always be written.
        let text = serde_json::to_vec(tracks).unwrap_or_default();
        if let Some(folder) = self.file.parent() {
            create_private_directory(&*self.os, folder)?;
        }
        write_private_file(&*self.os, &text, &self.file)
    }

    /// The track with this number, from 1, if `reference` is a number at all.
    ///
    /// # Errors
    ///
    /// When there was no search yet, or it did not find that many.
    pub fn track(&self, reference: &str) -> Result<Option<MusicTrack>, MusicError> {
        let Ok(number) = reference.parse::<usize>() else {
            return Ok(None);
        };
        // One that cannot be read is as good as none.
        let text = read_bounded(&*self.os, &self.file, LARGEST_SEARCH).unwrap_or_default();
        let tracks: Vec<MusicTrack> = serde_json::from_slice(&text).unwrap_or_default();
        if tracks.is_empty() {
            return Err(MusicError::NoSearchYet(reference.to_owned()));
        }
        let found = number.checked_sub(1).and_then(|index| tracks.get(index)).cloned();
        let count = tracks.len();
        let missing = || MusicError::NotFound(format!("{reference} (the last search had {count} results)"));
        found.ok_or_else(missing).map(Some)
    }
}

#[cfg(test)]
mod tests {
    use std::io;

    use kinhin_testkit::os::Call;
    use serde_json::{Value, json};
    use wiremock::matchers::{path, query_param};
    use wiremock::{Mock, MockServer, ResponseTemplate};

    use super::super::super::projects::tests::Rig;
    use super::super::address::tests::Names;
    use super::super::openverse::tests::{ID, entry, library};
    use super::super::track::tests::track;
    use super::*;

    const LAUNCH: &str = ".kinhin/videos/launch.yml";
    const OTHER: &str = "ba4670ee-0445-4743-b936-79db58f51c17";

    /// A project, and a library with one file in it.
    struct Bench {
        rig: Rig,
        server: MockServer,
        service: MusicService,
    }

    impl Bench {
        async fn new() -> Self {
            let server = MockServer::start().await;
            let audio = ResponseTemplate::new(200).set_body_bytes([7; 2048]);
            Mock::given(path("/a.mp3")).respond_with(audio).mount(&server).await;
            let service = MusicService {
                openverse: library(&server),
                lookup: Arc::new(Names(&[])),
            };
            let rig = Rig::new();
            Self { rig, server, service }
        }

        fn entry(&self, id: &str, title: &str) -> Value {
            entry(id, title, &format!("{}/a.mp3", self.server.uri()))
        }

        async fn serve(&self, page: &str, entries: &[Value]) {
            let answer = ResponseTemplate::new(200).set_body_json(json!({"results": entries}));
            let mock = Mock::given(query_param("page", page)).respond_with(answer);
            mock.mount(&self.server).await;
        }

        fn found(&self, license: &str) -> MusicTrack {
            MusicTrack {
                file_url: Some(format!("{}/a.mp3", self.server.uri())),
                file_type: Some("mp3".to_owned()),
                ..track(license)
            }
        }

        async fn add(&self, track: MusicTrack, place: MusicPlace<'_>) -> Result<Added, VideoError> {
            self.service.add(&self.rig.repository, track, place).await
        }

        async fn requests(&self) -> usize {
            self.server.received_requests().await.unwrap().len()
        }
    }

    fn titles(found: &MusicFound) -> Vec<&str> {
        found.tracks.iter().map(|track| &*track.title).collect()
    }

    /// `VideoMusicTests.testSearchFiltersByLengthAndFormatPutsBuiltInsFirstAndRemembersTheRows`
    #[tokio::test]
    async fn a_search_has_music_and_what_the_image_has_first() {
        let bench = Bench::new().await;
        let with = |id: &str, title: &str, key: &str, value: Value| {
            let mut entry = bench.entry(id, title);
            entry[key] = value;
            entry
        };
        let entries = [
            with("1", "Short blip", "duration", 2_000.into()),
            with("2", "Long", "duration", 900_000.into()),
            with("3", "Odd format", "filetype", "ogx".into()),
            with("4", "No length", "duration", Value::Null),
            with(ID, "Calm piano loop", "filetype", Value::Null),
            bench.entry(ID, "Again"),
        ];
        bench.serve("1", &entries).await;
        bench.serve("2", &[bench.entry(OTHER, "Second page")]).await;
        bench.serve("3", &[]).await;
        let mut query = MusicQuery {
            max_seconds: Some(600.0),
            ..MusicQuery::new(" calm piano ")
        };
        let found = bench.service.search(&query).await.unwrap();
        assert_eq!(
            titles(&found),
            ["First Light Particles", "Calm piano loop", "Second page"]
        );
        assert_eq!((found.warning, bench.requests().await), (None, 3));
        query.limit = 2;
        let found = bench.service.search(&query).await.unwrap();
        assert_eq!((found.tracks.len(), bench.requests().await), (2, 4));
        // The image has enough.
        query.limit = 1;
        let found = bench.service.search(&query).await.unwrap();
        assert_eq!((found.tracks.len(), bench.requests().await), (1, 4));
        query.words.clear();
        assert_eq!(bench.service.search(&query).await, Err(MusicError::EmptyQuery));
    }

    #[tokio::test]
    async fn no_search_reads_more_than_three_pages() {
        let bench = Bench::new().await;
        for page in ["1", "2", "3", "4"] {
            bench.serve(page, &[bench.entry(page, "x")]).await;
        }
        let found = bench.service.search(&MusicQuery::new("trap")).await.unwrap();
        assert_eq!((found.tracks.len(), bench.requests().await), (3, 3));
    }

    /// `VideoMusicTests.testBuiltInMatchesStillShowWhenTheLibraryIsUnreachable`
    #[tokio::test]
    async fn without_the_library_there_is_still_the_image() {
        let bench = Bench::new().await;
        let limited = ResponseTemplate::new(429);
        Mock::given(path("/v1/audio/"))
            .respond_with(limited)
            .mount(&bench.server)
            .await;
        let found = bench.service.search(&MusicQuery::new("calm piano")).await.unwrap();
        assert_eq!(titles(&found), ["First Light Particles"]);
        assert_eq!(found.warning, Some(MusicError::RateLimited(None)));
        let refused = bench.service.search(&MusicQuery::new("trap drums")).await;
        assert_eq!(refused, Err(MusicError::RateLimited(None)));
        assert_eq!(
            bench
                .service
                .track("first-light-particles")
                .await
                .unwrap()
                .creator
                .unwrap(),
            "Yoiyami"
        );
        assert!(bench.service.track("x").await.is_err());
    }

    /// `VideoMusicTests.testAddDownloadsRecordsProvenanceAndEditsTheConfigKeepingItsComments`
    #[tokio::test]
    async fn a_track_is_saved_and_the_video_plays_it() {
        let bench = Bench::new().await;
        let text = "# my launch video\nname: Launch   # keep this\n# music: { track: x }\nscenes:\n  - id: a\n";
        bench.rig.write(LAUNCH, text);
        let place = MusicPlace {
            volume: Some(0.3),
            ..MusicPlace::default()
        };
        let added = bench.add(bench.found("cc0"), place).await.unwrap();
        let saved = added.saved.unwrap();
        assert_eq!(std::fs::read(&saved.file).unwrap(), [7; 2048]);
        assert_eq!(saved.source, saved.file.with_extension("json"));
        let (video, file, edit) = added.video.unwrap();
        assert_eq!(
            (&*video, file, edit),
            ("launch", bench.rig.repository.at(LAUNCH), ConfigEdit::Done)
        );
        assert_eq!(
            bench.rig.text(LAUNCH),
            "# my launch video\nname: Launch   # keep this\nmusic:\n  track: \
             \".kinhin/videos/music/lofi-loop.mp3\"\n  volume: 0.3\n# music: { track: x }\nscenes:\n  - id: a\n"
        );
        assert_eq!(added.credit, None);
        assert_eq!(bench.rig.repository.videos(), ["launch"]);
    }

    /// `VideoMusicTests.testCCBYIsRefusedUnlessAskedForAndThenCarriesItsCredit`
    #[tokio::test]
    async fn a_track_that_asks_for_a_credit_gets_one() {
        let bench = Bench::new().await;
        bench.rig.write(LAUNCH, "name: x\nscenes: []\n");
        let refused = bench.add(bench.found("by"), MusicPlace::default()).await;
        let title = "Lofi Loop".to_owned();
        let not_allowed = MusicError::LicenseNotAllowed(title, "by".to_owned());
        assert_eq!(refused, Err(not_allowed.into()));
        assert_eq!(bench.requests().await, 0);
        let place = MusicPlace {
            allow_attribution: true,
            ..MusicPlace::default()
        };
        let added = bench.add(bench.found("by"), place).await.unwrap();
        assert_eq!(added.credit.unwrap(), "\"Lofi Loop\" is licensed under CC BY");
        let text = bench.rig.text(LAUNCH);
        assert!(
            text.contains("  credit: \"\\\"Lofi Loop\\\" is licensed under CC BY\"\nscenes"),
            "{text}"
        );
    }

    /// `VideoMusicTests.testTheVideoIsChosenBeforeDownloading`
    #[tokio::test]
    async fn the_video_is_known_before_anything_is_downloaded() {
        let bench = Bench::new().await;
        let add = |video: Option<&'static str>| {
            let place = MusicPlace {
                video,
                ..MusicPlace::default()
            };
            bench.add(bench.found("cc0"), place)
        };
        assert_eq!(add(None).await, Err(MusicError::NoVideos.into()));
        let names = ["a", "b"].map(str::to_owned).to_vec();
        for name in &names {
            bench.rig.write(&format!(".kinhin/videos/{name}.yml"), "name: x\n");
        }
        assert_eq!(add(None).await, Err(MusicError::NeedsVideo(names.clone()).into()));
        let unknown = VideoError::UnknownVideo("nope".to_owned(), names);
        assert_eq!(add(Some("nope")).await, Err(unknown));
        assert_eq!(bench.requests().await, 0);
        assert_eq!(add(Some("b")).await.unwrap().video.unwrap().0, "b");
        assert_eq!(bench.rig.text(".kinhin/videos/a.yml"), "name: x\n");
        let mut far = bench.found("cc0");
        far.file_url = Some("http://a.example/a.mp3".to_owned());
        let refused = bench
            .add(
                far.clone(),
                MusicPlace {
                    video: Some("b"),
                    ..MusicPlace::default()
                },
            )
            .await;
        assert!(refused.unwrap_err().to_string().ends_with("its link is not https"));
        far.file_url = None;
        assert!(bench.service.audio(&far).await.is_err());
    }

    /// `VideoMusicTests.testABuiltInTrackIsNamedInTheConfigAndDownloadsNothing`
    #[tokio::test]
    async fn a_track_of_the_image_is_only_named() {
        let bench = Bench::new().await;
        bench.rig.write(LAUNCH, "name: x\nmusic: false\nscenes: []\n");
        let built_in = built_in("first-light-particles").unwrap();
        let added = bench.add(built_in.clone(), MusicPlace::default()).await.unwrap();
        assert_eq!((added.saved, bench.requests().await), (None, 0));
        let text = bench.rig.text(LAUNCH);
        assert_eq!(
            text,
            "name: x\nmusic:\n  track: \"first-light-particles\"\nscenes: []\n"
        );
        let place = MusicPlace {
            only_save: true,
            ..MusicPlace::default()
        };
        let added = bench.add(built_in, place).await.unwrap();
        assert_eq!(added.lines, "music:\n  track: \"first-light-particles\"");
        assert_eq!(added.video, None);
    }

    /// `VideoMusicTests.testAJSONConfigIsNotRewrittenAndTheSnippetIsReturned`
    #[tokio::test]
    async fn a_file_that_kinhin_does_not_change_gets_lines_to_add() {
        for (file, text, edit, lines) in [
            (
                "launch.json",
                "{\"name\": \"x\"}",
                ConfigEdit::Json,
                "\"music\": {\n  \"credit\": \"\\\"Lofi Loop\\\" is licensed under CC BY\",\n  \"track\": \
                 \".kinhin/videos/music/lofi-loop.mp3\",\n  \"volume\": 0.5\n}",
            ),
            (
                "launch.yml",
                "music: {\n}\n",
                ConfigEdit::Unclear,
                "music:\n  track: \".kinhin/videos/music/lofi-loop.mp3\"\n  volume: 0.5\n  credit: \"\\\"Lofi \
                 Loop\\\" is licensed under CC BY\"",
            ),
        ] {
            let bench = Bench::new().await;
            let path = format!(".kinhin/videos/{file}");
            bench.rig.write(&path, text);
            let place = MusicPlace {
                volume: Some(0.5),
                allow_attribution: true,
                ..MusicPlace::default()
            };
            let added = bench.add(bench.found("by"), place).await.unwrap();
            assert_eq!((added.video.unwrap().2, &*added.lines), (edit, lines));
            assert_eq!(bench.rig.text(&path), text);
        }
    }

    #[tokio::test]
    async fn a_disk_that_refuses_leaves_the_video_as_it_was() {
        // The audio, where it is from, the video's file, and its new text.
        for nth in 1..=4 {
            let bench = Bench::new().await;
            bench.rig.write(LAUNCH, "name: x\n");
            bench.rig.os.fail(Call::Open, nth, io::ErrorKind::PermissionDenied);
            let refused = bench.add(bench.found("cc0"), MusicPlace::default()).await;
            assert!(refused.is_err_and(|error| !error.is_usage()));
            assert_eq!(bench.rig.text(LAUNCH), "name: x\n");
        }
    }

    /// `VideoMusicTests.testANumberNeedsASearchFirst` and `testSearchSucceedsWhenTheLastSearchCacheCannotBeWritten`
    #[test]
    fn a_number_means_a_track_of_the_last_search() {
        let rig = Rig::new();
        let last = LastSearch {
            os: Arc::clone(&rig.repository.os),
            file: rig.repository.at("state/last.json"),
        };
        assert_eq!(last.track("x"), Ok(None));
        assert_eq!(last.track("1"), Err(MusicError::NoSearchYet("1".to_owned())));
        last.remember(&[track("cc0"), track("by")]).unwrap();
        assert_eq!(last.track("2"), Ok(Some(track("by"))));
        for number in ["0", "9"] {
            let text = format!("{number} (the last search had 2 results)");
            assert_eq!(last.track(number), Err(MusicError::NotFound(text)));
        }
        let blocked = LastSearch {
            file: rig.write("file", "").join("last.json"),
            ..last
        };
        assert!(blocked.remember(&[]).is_err());
        let nowhere = LastSearch {
            file: PathBuf::new(),
            ..blocked
        };
        assert!(nowhere.remember(&[]).is_err());
    }
}
