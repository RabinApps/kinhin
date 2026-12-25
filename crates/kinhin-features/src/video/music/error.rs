//! What can go wrong with music. `MusicError` in `MusicTrack.swift`.

use super::super::FOLDER;

/// Why no music was found, or none added.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum MusicError {
    /// Nothing was asked for.
    #[error("search for what? For example: kinhin video music search \"calm piano\"")]
    EmptyQuery,
    /// This is a number, but nothing was searched for.
    #[error("\"{0}\" is not a number from a search yet. Run `kinhin video music search <words>` first")]
    NoSearchYet(String),
    /// There is no such track.
    #[error("no track \"{0}\": use a number from the last search, a built-in name, or an Openverse id")]
    NotFound(String),
    /// Not everybody may use the track. Its title, and its licence.
    #[error(
        "\"{0}\" is licensed {code}, which kinhin does not put in a video. It allows CC0 and public domain, and CC BY \
         with --license cc-by",
        code = if .1.is_empty() { "unknown".to_owned() } else { .1.to_uppercase() }
    )]
    LicenseNotAllowed(String, String),
    /// There are several videos, with these names.
    #[error("which video? Add --video <name>: {}", .0.join(", "))]
    NeedsVideo(Vec<String>),
    /// There is none.
    #[error(
        "there is no video in {FOLDER}/ to add it to. Run `kinhin video init` first, or use --no-config to just download \
         it"
    )]
    NoVideos,
    /// Too many searches, and in how many seconds it goes on.
    #[error(
        "the music library is rate limiting this machine (200 searches a day without an account; register an Openverse \
         application and set KINHIN_OPENVERSE_CLIENT_ID and KINHIN_OPENVERSE_CLIENT_SECRET for more). Try again in {}.",
        .0.map_or_else(|| "a minute".to_owned(), |seconds| format!("{seconds} seconds"))
    )]
    RateLimited(Option<u64>),
    /// The library did not answer, or not in its words.
    #[error("could not reach the music library: {0}")]
    Network(String),
    /// The track was not taken.
    #[error("did not download the track: {0}")]
    DownloadRefused(String),
}

impl MusicError {
    /// Whether another command line is the way out. Otherwise the network or a server is in the way.
    #[must_use]
    pub const fn is_usage(&self) -> bool {
        !matches!(self, Self::RateLimited(_) | Self::Network(_) | Self::DownloadRefused(_))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// `VideoMusicTests.testTheRateLimitMessagePointsAtRegistering`
    #[test]
    fn it_says_how_long_to_wait_and_what_a_licence_is() {
        let limited = |after| MusicError::RateLimited(after).to_string();
        assert!(limited(Some(9)).ends_with("KINHIN_OPENVERSE_CLIENT_SECRET for more). Try again in 9 seconds."));
        assert!(limited(None).ends_with("Try again in a minute."));
        let refused = |license: &str| MusicError::LicenseNotAllowed("T".to_owned(), license.to_owned()).to_string();
        assert!(refused("by-nc").starts_with("\"T\" is licensed BY-NC, which kinhin does not put in a video."));
        assert!(refused("").starts_with("\"T\" is licensed unknown, "));
    }
}
