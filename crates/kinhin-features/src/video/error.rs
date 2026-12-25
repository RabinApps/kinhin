//! What can go wrong with a video, in words that name the fix. `VideoError.swift`.

use super::FOLDER;
use super::music::MusicError;

/// Why a video is not made, or a file for it not written.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum VideoError {
    /// No file can have this name.
    #[error("\"{0}\" is not a valid video name (use letters, digits, - and _, with / for folders)")]
    InvalidName(String),
    /// There is a file at this path.
    #[error("{0} already exists; kinhin will not overwrite it")]
    AlreadyExists(String),
    /// The folder at this path has no videos at all.
    #[error("no {FOLDER}/ in {0}. Run `kinhin video init` there to create one")]
    NoVideosFolder(String),
    /// There is no video with the first name, but these.
    #[error("no video \"{0}\" in {FOLDER}/ (have: {names})", names = names(.0, .1))]
    UnknownVideo(String, Vec<String>),
    /// There is no theme with the first name to start from, but these.
    #[error("no built-in theme \"{0}\" to start from ({names})", names = .1.join(", "))]
    UnknownTheme(String, Vec<&'static str>),
    /// Nothing here runs containers.
    #[error(
        "videos build in a container, and neither Apple's `container` nor Docker is running. Install one (brew install \
         container && container system start, or Docker) and try again"
    )]
    NoRuntime,
    /// Something that is needed does not work, and why.
    #[error("{0}")]
    Unavailable(String),
    /// The image did not come. Its name, and why.
    #[error(
        "could not get the video image {0}: {1}. Check your network, or build it from a kinhin checkout (docker build -t \
         kinhin-video:local video/) and pass --image kinhin-video:local"
    )]
    NoImage(String, String),
    /// A program did not start, and why.
    #[error("could not start the build: {0}")]
    NotStarted(String),
    /// A container cannot be given the folder at this path.
    #[error("{0} contains a \":\", which a container mount cannot express. Move or rename the folder and try again")]
    UnmountablePath(String),
    /// The path does not say where the folder is, whatever folder somebody is in.
    #[error("'{0}' is not a full path")]
    RelativePath(String),
    /// There is no folder at this path.
    #[error("{0} is not a folder")]
    NotAFolder(String),
    /// Somebody else owns what is at this path.
    #[error("{0} belongs to another user, so this daemon does not use it")]
    OfAnotherUser(String),
    /// The build would see far more than a project.
    #[error("{0} has all your files in it, and a build sees the whole folder: choose the folder of a project")]
    TooWide(String),
    /// What is at this path is really somewhere else.
    #[error("{0} leads out of the project, so this daemon does not use it")]
    LeadsOutside(String),
    /// Something at this path cannot be read or written, and why.
    #[error("{0}: {1}")]
    Disk(String, String),
    /// Something about music.
    #[error(transparent)]
    Music(#[from] MusicError),
    /// Somebody cancelled it. Its container is gone.
    #[error("cancelled")]
    Cancelled,
}

impl VideoError {
    /// Whether another command line, or another file, is the way out. Otherwise something on the machine or the network is
    /// in the way.
    #[must_use]
    pub const fn is_usage(&self) -> bool {
        match self {
            Self::Music(error) => error.is_usage(),
            Self::NoRuntime
            | Self::Unavailable(_)
            | Self::NoImage(..)
            | Self::NotStarted(_)
            | Self::Disk(..)
            | Self::Cancelled => false,
            _ => true,
        }
    }
}

fn names(asked: &str, known: &[String]) -> String {
    if known.is_empty() {
        format!("none yet (run `kinhin video init {asked}`)")
    } else {
        known.join(", ")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_missing_video_names_the_others_or_how_to_make_it() {
        let missing = |known: &[&str]| {
            let known = known.iter().map(|name| (*name).to_owned()).collect();
            VideoError::UnknownVideo("x".to_owned(), known).to_string()
        };
        assert_eq!(missing(&["a", "b"]), "no video \"x\" in .kinhin/videos/ (have: a, b)");
        assert_eq!(
            missing(&[]),
            "no video \"x\" in .kinhin/videos/ (have: none yet (run `kinhin video init x`))"
        );
    }

    #[test]
    fn what_the_machine_lacks_is_no_mistake_of_the_user() {
        assert!(VideoError::InvalidName(String::new()).is_usage());
        assert!(VideoError::from(MusicError::EmptyQuery).is_usage());
        for error in [
            VideoError::NoRuntime,
            VideoError::Cancelled,
            MusicError::Network(String::new()).into(),
        ] {
            assert!(!error.is_usage());
        }
    }
}
