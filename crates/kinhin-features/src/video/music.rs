//! Openly licensed music for videos: found in Openverse, kept in the project with where it came from, and named in the file
//! of a video. `Sources/KinhinKit/Video/Music`.

mod address;
mod config;
mod download;
mod error;
mod library;
mod listing;
mod openverse;
mod service;
mod track;

pub use address::{Lookup, SystemLookup};
pub(super) use config::quoted;
pub use error::MusicError;
pub use library::{MusicSource, SavedTrack};
pub use listing::{MusicListing, MusicUse, SavedMusic, list_music};
pub use openverse::{Application, Openverse};
pub use service::{Added, ConfigEdit, LastSearch, MusicFound, MusicPlace, MusicQuery, MusicService};
pub use track::{MusicTrack, Origin, license_name};
