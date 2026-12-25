//! `video music`. `VideoMusicCommand.swift`.

mod preview;
mod table;

use std::sync::Arc;

use kinhin_core::os::SystemOs;
use kinhin_domain::BuildKind;
use kinhin_features::video::music::{
    Added, Application, ConfigEdit, LastSearch, MusicError, MusicPlace, MusicQuery, MusicService, MusicTrack,
    Openverse, SystemLookup, license_name, list_music,
};
use kinhin_features::video::{FOLDER, Repository};

use super::{NONE_YET, failure, repository, text};
use crate::arguments::{AddMusic, Amount, MusicCommand, SearchMusic, ShowProject};
use crate::commands::VERSION;
use crate::failure::Failure;
use crate::output::Output;
use crate::process::Machine;

pub(super) async fn run(machine: &Machine, command: MusicCommand, output: &mut Output) -> Result<u8, Failure> {
    match command {
        MusicCommand::Search(asked) => search(machine, &asked, output).await,
        MusicCommand::Preview { track } => preview::run(machine, &track, output).await,
        MusicCommand::Add(asked) => add(machine, &asked, output).await,
        MusicCommand::List(asked) => {
            list(machine, &asked, output);
            Ok(0)
        }
    }
}

fn wrong(error: MusicError) -> Failure {
    failure(error.into())
}

fn service(machine: &Machine) -> Result<MusicService, Failure> {
    let [stand_in, id, secret] = [
        "KINHIN_OPENVERSE_URL",
        "KINHIN_OPENVERSE_CLIENT_ID",
        "KINHIN_OPENVERSE_CLIENT_SECRET",
    ]
    .map(|name| text(machine, name));
    // Only for tests: whoever answers there says where tracks are.
    let stand_in = stand_in.filter(|_| machine.build == BuildKind::Debug);
    let application = Application::new(id.as_deref(), secret.as_deref());
    let openverse = Openverse::new(stand_in.as_deref(), application, VERSION).map_err(wrong)?;
    Ok(MusicService {
        openverse,
        lookup: Arc::new(SystemLookup),
    })
}

/// What was found last, for the numbers that people type.
fn last_search(machine: &Machine) -> LastSearch {
    LastSearch {
        os: Arc::new(SystemOs),
        file: machine.paths().state().join("video-music-search.json"),
    }
}

/// The track with this number, name or id.
async fn track(machine: &Machine, service: &MusicService, reference: &str) -> Result<MusicTrack, Failure> {
    let found = match last_search(machine).track(reference) {
        Ok(Some(track)) => Ok(track),
        Ok(None) => service.track(reference).await,
        Err(error) => Err(error),
    };
    found.map_err(wrong)
}

async fn search(machine: &Machine, asked: &SearchMusic, output: &mut Output) -> Result<u8, Failure> {
    let query = MusicQuery {
        limit: asked.limit,
        min_seconds: asked.min_seconds.0,
        max_seconds: asked.max_seconds.map(|Amount(seconds)| seconds),
        allow_attribution: asked.license.allows_attribution(),
        ..MusicQuery::new(&asked.words.join(" "))
    };
    let found = service(machine)?.search(&query).await.map_err(wrong)?;
    last_search(machine).remember(&found.tracks)?;
    if let Some(warning) = found.warning {
        output.warn(&format!("{warning}. Showing the built-in tracks only."));
    }
    if asked.json {
        output.print_json(&found.tracks);
        return Ok(0);
    }
    if found.tracks.is_empty() {
        let (words, seconds) = (&query.words, query.min_seconds.trunc());
        output.print(&format!(
            "nothing found for \"{words}\" (CC0 and public domain, at least {seconds} s)."
        ));
        output.print("Try other words, --min-seconds 5, or --license cc-by.");
        return Ok(0);
    }
    output.print(&table::of(&found.tracks));
    output
        .print("\nListen with `kinhin video music preview <number>`; add one with `kinhin video music add <number>`.");
    output.print("Licenses are as declared by the source. You are responsible for how you use a track.");
    Ok(0)
}

async fn add(machine: &Machine, asked: &AddMusic, output: &mut Output) -> Result<u8, Failure> {
    let repository = repository(machine, &asked.project);
    let service = service(machine)?;
    let track = track(machine, &service, &asked.track).await?;
    let place = MusicPlace {
        video: asked.video.as_deref(),
        only_save: asked.no_config,
        volume: asked.volume.map(|Amount(volume)| volume),
        allow_attribution: asked.license.allows_attribution(),
    };
    let added = service.add(&repository, track, place).await.map_err(failure)?;
    conclude(&repository, &added, output);
    Ok(0)
}

fn conclude(repository: &Repository, added: &Added, output: &mut Output) {
    let track = &added.track;
    let license = license_name(&track.license, track.license_version.as_deref());
    output.print(&format!("{}{} ({license})", track.title, by(track.creator.as_deref())));
    if let Some(saved) = &added.saved {
        output.print(&format!("saved {}", repository.relative(&saved.file)));
    }
    let todo = match &added.video {
        Some((video, file, ConfigEdit::Done)) => {
            output.print(&format!(
                "set music in {FOLDER}/{video} ({})",
                repository.relative(file)
            ));
            None
        }
        Some((_, file, ConfigEdit::Json)) => Some(format!(
            "{} is JSON, so it was not edited. Add this by hand:",
            repository.relative(file)
        )),
        Some((_, file, ConfigEdit::Unclear)) => Some(format!(
            "{} was not edited, because kinhin cannot tell where its music goes. Add this by hand:",
            repository.relative(file)
        )),
        None => Some("Add this to a video's config:".to_owned()),
    };
    if let Some(todo) = todo {
        output.print(&todo);
        output.print(&added.lines);
    }
    if let Some(credit) = &added.credit {
        output.print(&format!("\nCredit required in your video description:\n  {credit}"));
    }
}

fn by(creator: Option<&str>) -> String {
    creator.map(|creator| format!(" by {creator}")).unwrap_or_default()
}

fn list(machine: &Machine, asked: &ShowProject, output: &mut Output) {
    let listing = list_music(&repository(machine, &asked.project));
    if asked.json {
        output.print_json(&listing);
        return;
    }
    if listing.videos.is_empty() {
        output.print(&format!("no videos in {FOLDER}/. {NONE_YET}"));
        return;
    }
    output.print("VIDEOS");
    for video in &listing.videos {
        let volume = video.volume.map(|volume| format!(" (volume {volume})"));
        let volume = volume.unwrap_or_default();
        output.print(&format!("  {}: {}{volume}", video.video, video.track));
    }
    if !listing.saved.is_empty() {
        output.print(&format!("\nSAVED TRACKS ({FOLDER}/music/)"));
    }
    for saved in &listing.saved {
        let track = &saved.track;
        let (by, license) = (by(track.creator.as_deref()), license_name(&track.license, None));
        let used = if saved.used_by.is_empty() {
            "unused".to_owned()
        } else {
            format!("used by {}", saved.used_by.join(", "))
        };
        output.print(&format!("  {}: {}{by}, {license}, {used}", track.file, track.title));
    }
}
