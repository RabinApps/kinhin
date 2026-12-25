//! A track, and which ones may be used. `MusicTrack.swift` and `BuiltInMusic.swift`.

use std::sync::LazyLock;

use serde::{Deserialize, Serialize};

use super::MusicError;

/// Where a track is.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum Origin {
    /// In the video image, by its name.
    BuiltIn,
    /// In Openverse. It is downloaded when it is added.
    Openverse,
}

/// Music for a video.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct MusicTrack {
    /// Where it is.
    pub origin: Origin,
    /// Its id in Openverse, or its name in the image.
    pub id: String,
    /// Its title.
    pub title: String,
    /// Who made it.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub creator: Option<String>,
    /// The code of its licence: `cc0`, `pdm`, `by`.
    pub license: String,
    /// The version of that.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub license_version: Option<String>,
    /// Its text.
    #[serde(rename = "licenseURL", skip_serializing_if = "Option::is_none")]
    pub license_url: Option<String>,
    /// Who published it, such as `freesound`.
    pub source: String,
    /// The page where a person can hear it and read its terms.
    #[serde(rename = "landingURL", skip_serializing_if = "Option::is_none")]
    pub landing_url: Option<String>,
    /// The file itself.
    #[serde(rename = "fileURL", skip_serializing_if = "Option::is_none")]
    pub file_url: Option<String>,
    /// What kind of file that is, such as `mp3`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub file_type: Option<String>,
    /// How long it is.
    #[serde(with = "short_number", skip_serializing_if = "Option::is_none", default)]
    pub seconds: Option<f64>,
    /// How large the file is, in bytes.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub file_size: Option<u64>,
    /// How its source credits it.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub attribution: Option<String>,
    /// What it sounds like, for one of the image.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub summary: Option<String>,
}

impl MusicTrack {
    /// The line that names its maker, if the licence asks for one.
    pub(super) fn credit(&self) -> Option<String> {
        if !self.license.eq_ignore_ascii_case(WITH_CREDIT) {
            return None;
        }
        if let Some(line) = self.attribution.as_ref().filter(|line| !line.is_empty()) {
            return Some(line.clone());
        }
        let by = self.creator.as_ref().filter(|creator| !creator.is_empty());
        let by = by.map(|creator| format!(" by {creator}")).unwrap_or_default();
        let license = license_name(&self.license, self.license_version.as_deref());
        let link = self.license_url.as_ref().map(|url| format!(" ({url})"));
        let link = link.unwrap_or_default();
        Some(format!("\"{}\"{by} is licensed under {license}{link}", self.title))
    }

    /// Checks that everybody may use it. One that asks for a credit only passes with `allow_attribution`.
    pub(super) fn require_license(&self, allow_attribution: bool) -> Result<(), MusicError> {
        let code = self.license.to_lowercase();
        let is_allowed = license_codes(allow_attribution).contains(&&*code);
        // Those in the image were chosen for that.
        let is_allowed = is_allowed || self.origin == Origin::BuiltIn;
        is_allowed
            .then_some(())
            .ok_or_else(|| MusicError::LicenseNotAllowed(self.title.clone(), self.license.clone()))
    }
}

/// The licence that allows everything as long as the maker is named.
const WITH_CREDIT: &str = "by";

/// The licences that let everybody use a track: those without any condition, and with `allow_attribution` the one that
/// asks for a credit. One that forbids commerce or changes, or passes itself on, is never among them.
pub(super) const fn license_codes(allow_attribution: bool) -> &'static [&'static str] {
    if allow_attribution {
        &["cc0", "pdm", WITH_CREDIT]
    } else {
        &["cc0", "pdm"]
    }
}

/// A licence as people write it.
#[must_use]
pub fn license_name(code: &str, version: Option<&str>) -> String {
    let name = match &*code.to_lowercase() {
        "cc0" => "CC0".to_owned(),
        "pdm" => "Public Domain Mark".to_owned(),
        other => format!("CC {}", other.to_uppercase()),
    };
    match version.filter(|version| !version.is_empty()) {
        Some(version) => format!("{name} {version}"),
        None => name,
    }
}

/// The tracks in the image: `video/music/catalog.json`.
static BUILT_IN: LazyLock<[MusicTrack; 1]> = LazyLock::new(|| {
    [MusicTrack {
        origin: Origin::BuiltIn,
        id: "first-light-particles".to_owned(),
        title: "First Light Particles".to_owned(),
        creator: Some("Yoiyami".to_owned()),
        license: "cc0".to_owned(),
        license_version: Some("1.0".to_owned()),
        license_url: Some("https://creativecommons.org/publicdomain/zero/1.0/".to_owned()),
        source: "opengameart".to_owned(),
        landing_url: Some("https://opengameart.org/node/182244".to_owned()),
        file_url: None,
        file_type: Some("wav".to_owned()),
        seconds: None,
        file_size: None,
        attribution: None,
        summary: Some("calm atmospheric piano and pads, no percussion".to_owned()),
    }]
});

/// The track of the image with this name.
pub(super) fn built_in(name: &str) -> Option<MusicTrack> {
    let name = name.to_lowercase();
    BUILT_IN.iter().find(|track| track.id == name).cloned()
}

/// The tracks of the image that have every word of `query` in what is known about them.
pub(super) fn built_in_matches(query: &str) -> Vec<MusicTrack> {
    let query = query.to_lowercase();
    let words = query.split(|letter: char| !letter.is_alphanumeric());
    let words: Vec<_> = words.filter(|word| !word.is_empty()).collect();
    let is_match = |track: &&MusicTrack| {
        let more = [&track.creator, &track.summary].map(|text| text.as_deref().unwrap_or_default());
        let known = [&track.title, more[0], more[1], &track.id].join(" ").to_lowercase();
        !words.is_empty() && words.iter().all(|word| known.contains(word))
    };
    BUILT_IN.iter().filter(is_match).cloned().collect()
}

/// A whole number is written without `.0`, as everywhere else in kinhin's JSON.
pub(super) mod short_number {
    use serde::{Deserialize, Deserializer, Serialize, Serializer};

    #[derive(Serialize)]
    #[serde(untagged)]
    enum Number {
        Whole(i64),
        Other(Option<f64>),
    }

    pub(in crate::video::music) fn serialize<S, N>(number: &N, serializer: S) -> Result<S::Ok, S::Error>
    where
        S: Serializer,
        N: Copy + Into<Option<f64>>,
    {
        let number: Option<f64> = (*number).into();
        let whole = number.and_then(|number| format!("{number}").parse().ok());
        whole.map_or(Number::Other(number), Number::Whole).serialize(serializer)
    }

    pub(in crate::video::music) fn deserialize<'a, D: Deserializer<'a>>(from: D) -> Result<Option<f64>, D::Error> {
        Option::deserialize(from)
    }
}

#[cfg(test)]
pub(super) mod tests {
    use std::fs;

    use serde_json::{Value, json};

    use super::*;

    /// A track of Openverse with this licence.
    pub(in crate::video::music) fn track(license: &str) -> MusicTrack {
        MusicTrack {
            origin: Origin::Openverse,
            id: "2f5d351d-a1de-41d9-ba70-c73ba285c875".to_owned(),
            title: "Lofi Loop".to_owned(),
            license: license.to_owned(),
            source: "freesound".to_owned(),
            license_url: None,
            license_version: None,
            creator: None,
            landing_url: None,
            summary: None,
            seconds: Some(40.0),
            ..BUILT_IN[0].clone()
        }
    }

    /// `VideoMusicTests.testOnlyReusableLicensesPassAndCCBYNeedsAskingForAndCredit`
    #[test]
    fn only_what_everybody_may_use_passes() {
        for (code, plain, credited) in [
            ("cc0", true, true),
            ("PDM", true, true),
            ("by", false, true),
            ("by-nc", false, false),
            ("by-sa", false, false),
            ("by-nd", false, false),
            ("", false, false),
        ] {
            let is_allowed = |allow| track(code).require_license(allow).is_ok();
            assert_eq!((is_allowed(false), is_allowed(true)), (plain, credited), "{code}");
        }
        let odd = MusicTrack {
            license: "odd".to_owned(),
            ..BUILT_IN[0].clone()
        };
        assert_eq!(odd.require_license(false), Ok(()));
    }

    #[test]
    fn a_credit_is_given_where_one_is_due() {
        assert_eq!(track("cc0").credit(), None);
        let mut by = track("by");
        assert_eq!(by.credit().unwrap(), "\"Lofi Loop\" is licensed under CC BY");
        by.creator = Some("holizna".to_owned());
        by.license_version = Some("4.0".to_owned());
        by.license_url = Some("https://x.example".to_owned());
        let text = "\"Lofi Loop\" by holizna is licensed under CC BY 4.0 (https://x.example)";
        assert_eq!(by.credit().unwrap(), text);
        by.attribution = Some("As the source says.".to_owned());
        assert_eq!(by.credit().unwrap(), "As the source says.");
        assert_eq!(license_name("pdm", Some("")), "Public Domain Mark");
        assert_eq!(license_name("CC0", Some("1.0")), "CC0 1.0");
    }

    /// `VideoMusicTests.testTheBuiltInTrackMatchesTheCatalogTheImageShips`
    #[test]
    fn the_tracks_of_the_image_are_known() {
        let path = concat!(env!("CARGO_MANIFEST_DIR"), "/../../video/music/catalog.json");
        let catalog: Value = serde_json::from_slice(&fs::read(path).unwrap()).unwrap();
        let tracks = catalog["tracks"].as_object().unwrap();
        assert_eq!(tracks.len(), BUILT_IN.len());
        for built in BUILT_IN.iter() {
            let entry = &tracks[&built.id];
            assert_eq!(entry["title"], built.title);
            assert_eq!(entry["artist"], json!(built.creator));
            assert_eq!(entry["page"], json!(built.landing_url));
            assert_eq!(entry["mood"], json!(built.summary));
            assert!(
                entry["license"]
                    .as_str()
                    .unwrap()
                    .to_lowercase()
                    .starts_with(&built.license)
            );
        }
        assert_eq!(built_in_matches("calm, PIANO").len(), 1);
        assert!(built_in_matches("trap drums").is_empty() && built_in_matches(" - ").is_empty());
        assert_eq!(built_in("First-Light-Particles").as_ref(), Some(&BUILT_IN[0]));
        assert_eq!(built_in("x"), None);
    }

    #[test]
    fn a_track_has_the_names_of_swift_in_json() {
        let mut one = track("cc0");
        one.file_url = Some("https://x.example/a.mp3".to_owned());
        let document = serde_json::to_value(&one).unwrap();
        assert_eq!(
            document,
            json!({
                "origin": "openverse", "id": one.id, "title": "Lofi Loop", "license": "cc0", "source": "freesound",
                "fileURL": "https://x.example/a.mp3", "fileType": "wav", "seconds": 40
            })
        );
        assert_eq!(serde_json::from_value::<MusicTrack>(document).unwrap(), one);
        one.seconds = Some(1.5);
        assert_eq!(serde_json::to_value(&one).unwrap()["seconds"], 1.5);
    }
}
