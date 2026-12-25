//! What a client asks about videos and their music.

use kinhin_schema::rpc::{
    RpcMethod, VideoCreateRequest, VideoMusicAddRequest, VideoMusicSearchRequest, VideoProjectsRequest,
};

use super::{Payload, Undecodable};

const NEEDS_PROJECT: Undecodable = Undecodable::Payload(r#"expected {"repository": "..."}"#);
const NEEDS_VIDEO: Undecodable = Undecodable::Payload(r#"expected {"repository": "...", "video": "..."}"#);
const NEEDS_QUERY: Undecodable = Undecodable::Payload(r#"expected {"query": "...", "allowAttribution"?: false}"#);
const NEEDS_TRACK: Undecodable = Undecodable::Payload(
    r#"expected {"repository": "...", "video": "...", "track": "...", "volume"?: 0.35, "allowAttribution"?: false}"#,
);

/// Something about the videos of a project. A `repository` is the absolute path of its folder on this machine.
#[derive(Clone, Debug, PartialEq)]
pub enum VideoCall {
    /// Answers a `VideoProjectsReply`.
    Projects(VideoProjectsRequest),
    /// Writes a first version of a video. Answers a `VideoProjectsReply` with it.
    Create(VideoCreateRequest),
    /// Looks for music in Openverse. Answers a `VideoMusicSearchReply`.
    SearchMusic(VideoMusicSearchRequest),
    /// Saves a track in the project and has a video play it. Answers a `VideoMusicAddReply`.
    AddMusic(VideoMusicAddRequest),
}

/// The loudest that a track plays, as for `kinhin video music add`.
const LOUDEST: f64 = 1.5;

impl Payload<'_> {
    /// What the `video_*` methods ask.
    pub(super) fn about_videos(&self) -> Result<VideoCall, Undecodable> {
        match &self.request.method {
            RpcMethod::VideoCreate => self.read().map(VideoCall::Create).ok_or(NEEDS_VIDEO),
            RpcMethod::VideoMusicSearch => self.read().map(VideoCall::SearchMusic).ok_or(NEEDS_QUERY),
            RpcMethod::VideoMusicAdd => self
                .read()
                .filter(is_audible)
                .map(VideoCall::AddMusic)
                .ok_or(NEEDS_TRACK),
            _ => self.read().map(VideoCall::Projects).ok_or(NEEDS_PROJECT),
        }
    }
}

fn is_audible(asked: &VideoMusicAddRequest) -> bool {
    asked.volume.is_none_or(|volume| (0.0..=LOUDEST).contains(&volume))
}
