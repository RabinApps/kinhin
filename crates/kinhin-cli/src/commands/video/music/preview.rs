//! Plays a track with the player that macOS has. Elsewhere there is none that is always there, so the page has to do.

use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::process;
use std::time::Duration;

use kinhin_core::command::{Command, CommandError};
use kinhin_core::os::{Os, SystemOs};
use kinhin_core::paths::Platform;
use kinhin_features::video::VideoError;
use kinhin_features::video::music::Origin;
use tokio_util::sync::CancellationToken;

use super::{service, track, wrong};
use crate::commands::foreground::until_ended;
use crate::commands::video::failure;
use crate::failure::{Failure, RUNTIME};
use crate::output::Output;
use crate::process::Machine;

const PLAYER: &str = "/usr/bin/afplay";
/// A track is a few minutes long, and a player that hangs is not waited for all night.
const LONGEST: Duration = Duration::from_hours(2);

pub(super) async fn run(machine: &Machine, reference: &str, output: &mut Output) -> Result<u8, Failure> {
    let service = service(machine)?;
    let track = track(machine, &service, reference).await?;
    if let Some(page) = &track.landing_url {
        output.print(&format!("{}: {page}", track.title));
    }
    if track.origin == Origin::BuiltIn {
        output.print("A built-in track plays from the video image; open the page above to hear it.");
        return Ok(0);
    }
    if machine.platform != Platform::MacOs {
        let text = "kinhin plays tracks on macOS only; open the page above to hear it";
        return Err(Failure::new(text, RUNTIME));
    }
    let ended = machine.listen_in_terminal()?;
    let cancel = CancellationToken::new();
    let work = async {
        let (audio, kind) = tokio::select! {
            biased;
            () = cancel.cancelled() => return Err(failure(VideoError::Cancelled)),
            audio = service.audio(&track) => audio.map_err(wrong)?,
        };
        let name = format!("track.{kind}");
        let folder = Folder::new(&machine.temporary_directory)
            .and_then(|folder| fs::write(folder.0.join(&name), audio).map(|()| folder));
        let folder = folder.map_err(|error| cannot(&error))?;
        play(machine, &folder.0.join(name), &cancel, output).await
    };
    until_ended(work, ended, &cancel).await
}

fn cannot(error: &io::Error) -> Failure {
    Failure::new(format!("could not keep the track to play it: {error}"), RUNTIME)
}

async fn play(machine: &Machine, file: &Path, cancel: &CancellationToken, output: &mut Output) -> Result<u8, Failure> {
    let command = Command {
        timeout: LONGEST,
        ..Command::new(PLAYER, [file.display().to_string()])
    };
    match machine.runner.run(&command, cancel).await {
        Ok(played) if played.succeeded() => {}
        Ok(played) => output.warn(&format!("afplay exited {}", played.exit_code)),
        Err(CommandError::Cancelled) => return Err(failure(VideoError::Cancelled)),
        Err(error) => return Err(error.into()),
    }
    Ok(0)
}

/// A folder that only this user can look into, until it goes.
struct Folder(PathBuf);

impl Folder {
    fn new(parent: &Path) -> io::Result<Self> {
        let path = parent.join(format!("kinhin-preview-{}", process::id()));
        // It fails when there is something with this name, so nobody else can have prepared it.
        SystemOs.create_dir(&path, 0o700).map(|()| Self(path))
    }
}

impl Drop for Folder {
    fn drop(&mut self) {
        // The system clears its folder for short-lived files too.
        fs::remove_dir_all(&self.0).ok();
    }
}
