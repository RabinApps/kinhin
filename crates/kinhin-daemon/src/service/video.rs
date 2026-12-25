//! `video_projects`, `video_create` and the music for videos. `job_start` builds one.

use kinhin_core::redact::LogRedactor;
use kinhin_domain::Redactor;
use kinhin_features::video::music::{
    Added, ConfigEdit, MusicListing, MusicPlace, MusicQuery, MusicTrack, Origin, SavedMusic, license_name, list_music,
};
use kinhin_features::video::{Repository, write_starter};
use kinhin_schema::rpc::{
    VideoCreateRequest, VideoMusicAddReply, VideoMusicAddRequest, VideoMusicSearchReply, VideoMusicSearchRequest,
    VideoMusicTrack, VideoMusicUse, VideoProjectsReply, VideoSavedTrack,
};

use super::Service;
use crate::call::VideoCall;
use crate::{Answer, Refusal};

impl Service {
    pub(super) async fn videos(&self, asked: VideoCall) -> Result<Answer, Refusal> {
        match asked {
            VideoCall::Projects(asked) => self.project(asked.repository, |_| Ok(())).await,
            VideoCall::Create(VideoCreateRequest { repository, video }) => {
                self.project(repository, move |project| Ok(write_starter(project, &video).map(drop)?))
                    .await
            }
            VideoCall::SearchMusic(asked) => self.search_music(&asked).await,
            VideoCall::AddMusic(asked) => self.add_music(asked).await,
        }
    }

    /// Does `change` in the project at `path` and tells what is there then.
    async fn project(
        &self,
        path: String,
        change: impl FnOnce(&Repository) -> Result<(), Refusal> + Send + 'static,
    ) -> Result<Answer, Refusal> {
        let looked = self.workshop.away(move |workshop| {
            let project = workshop.video_project(&path)?;
            change(&project)?;
            Ok(told(path, &project, &workshop.redactor))
        });
        looked.await.flatten().and_then(|reply| Answer::with(&reply))
    }

    async fn search_music(&self, asked: &VideoMusicSearchRequest) -> Result<Answer, Refusal> {
        let query = MusicQuery {
            allow_attribution: asked.allow_attribution == Some(true),
            ..MusicQuery::new(&asked.query)
        };
        let found = self.workshop.music()?.search(&query).await?;
        Answer::with(&VideoMusicSearchReply {
            tracks: found.tracks.into_iter().map(track).collect(),
            warning: found.warning.map(|warning| warning.to_string()),
        })
    }

    async fn add_music(&self, asked: VideoMusicAddRequest) -> Result<Answer, Refusal> {
        let path = asked.repository;
        let project = self.workshop.away(move |workshop| Ok(workshop.video_project(&path)?));
        let project = project.await.flatten()?;
        // Before the library is asked for a track that has no place to go.
        project.require_video(&asked.video)?;
        let music = self.workshop.music()?;
        let track = music.track(&asked.track).await?;
        let place = MusicPlace {
            video: Some(&asked.video),
            only_save: false,
            volume: asked.volume,
            allow_attribution: asked.allow_attribution == Some(true),
        };
        let added = music.add(&project, track, place).await?;
        Answer::with(&now_there(&project, added))
    }
}

fn told(repository: String, project: &Repository, redactor: &LogRedactor) -> VideoProjectsReply {
    let MusicListing { videos, saved } = list_music(project);
    let saved_track = |SavedMusic { track, used_by }| VideoSavedTrack {
        file: track.file,
        title: redactor.redact(&track.title),
        creator: track.creator.map(|creator| redactor.redact(&creator)),
        license: license_name(&track.license, None),
        source: redactor.redact(&track.source),
        page: track.landing_url.map(|page| redactor.redact(&page)),
        used_by,
    };
    let music = videos.iter().map(|used| VideoMusicUse {
        video: used.video.clone(),
        track: redactor.redact(&used.track),
        volume: used.volume,
    });
    VideoProjectsReply {
        repository,
        output_path: project.output_folder().display().to_string(),
        music: music.collect(),
        saved_tracks: saved.into_iter().map(saved_track).collect(),
        videos: videos.into_iter().map(|used| used.video).collect(),
    }
}

fn track(track: MusicTrack) -> VideoMusicTrack {
    VideoMusicTrack {
        built_in: track.origin == Origin::BuiltIn,
        license: license_name(&track.license, None),
        id: track.id,
        title: track.title,
        creator: track.creator,
        source: track.source,
        duration_seconds: track.seconds,
        page: track.landing_url,
    }
}

fn now_there(project: &Repository, added: Added) -> VideoMusicAddReply {
    let is_edited = added.video.is_some_and(|(_, _, edit)| edit == ConfigEdit::Done);
    VideoMusicAddReply {
        file: added.saved.map(|saved| project.relative(&saved.file)),
        lines: (!is_edited).then_some(added.lines),
        credit: added.credit,
    }
}
