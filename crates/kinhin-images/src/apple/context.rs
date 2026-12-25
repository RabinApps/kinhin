//! The folder that `container build` reads: a Dockerfile and the scripts it runs.
//!
//! The scripts are mounted while they run, so that they leave no layer in the image. The user's may hold a token. Therefore
//! only the user can read the folder, and it goes with the bake, or with the next one when kinhin was killed.

use std::io::ErrorKind;
use std::path::{Path, PathBuf};
use std::sync::Arc;

use kinhin_bootstrap::toolchains::ToolchainsInstall;
use kinhin_core::file_lock::{FileLock, IfHeld};
use kinhin_core::log::Log;
use kinhin_core::os::Os;
use kinhin_core::private_file::{create_private_directory, write_private_file};
use tempfile::TempDir;

use super::{COMPONENT, toolchains_script};
use crate::ImageError;
use crate::linux::LinuxScripts;

/// Held while there is such a folder.
const LOCK: &str = "container-image.lock";
/// What the name of the folder begins with.
const PREFIX: &str = "container-bake-";
/// Where the build sees the scripts.
const MOUNT: &str = "/kinhin-bake";
const INSTALL: &str = "install.sh";
pub(super) const TOOLCHAINS: &str = "toolchains.sh";
pub(super) const PROVISION: &str = "provision.sh";
/// What the first step says when the base has no `apt-get`. It is not in the Dockerfile as such, which a failed build also
/// prints.
pub(super) const NOT_DEBIAN: &str = "kinhin: base image has no apt-get";

/// A file of the folder: its own folder in it, its name and what it holds.
pub(super) type ContextFile = (&'static str, &'static str, Vec<u8>);

/// The files that make an image from `base`. `unique` is what no other bake has.
pub(super) fn files(base: &str, scripts: &LinuxScripts, unique: &str) -> Vec<ContextFile> {
    let LinuxScripts {
        install,
        toolchains,
        provision,
    } = scripts;
    let toolchains = toolchains.as_ref().map(|install| toolchains_script(install, unique));
    // The user's script has a folder of its own, and so a change to it does not repeat the steps before.
    let steps = [
        Some(("bake", INSTALL, install.clone().into_bytes())),
        toolchains.map(|script| ("bake-toolchains", TOOLCHAINS, script.into_bytes())),
        provision
            .as_ref()
            .map(|script| ("bake-provision", PROVISION, script.text.clone())),
    ];
    let mut files: Vec<ContextFile> = steps.into_iter().flatten().collect();
    let dockerfile = dockerfile(base, &files);
    files.push(("", "Dockerfile", dockerfile.into_bytes()));
    files
}

/// The files that put one more layer on `image`, which stays as it is otherwise. The script is another one each time: the
/// builder would take the layer that it kept for one that was put on an older image of this name.
pub(super) fn layer(image: &str, install: &ToolchainsInstall, unique: &str) -> Vec<ContextFile> {
    let script = format!("{}\n# kinhin: added {unique}\n", install.script);
    let step: ContextFile = ("bake-toolchains", TOOLCHAINS, script.into_bytes());
    let dockerfile = format!("FROM {image}\n{}\n", run(&step));
    vec![step, ("", "Dockerfile", dockerfile.into_bytes())]
}

fn dockerfile(base: &str, steps: &[ContextFile]) -> String {
    let apt = r"RUN command -v apt-get >/dev/null || { printf 'kinhin: base image has no %s\n' apt-get >&2; exit 1; }";
    let mut lines = vec![
        format!("FROM {base}"),
        "USER root".to_owned(),
        "ENTRYPOINT []".to_owned(),
        apt.to_owned(),
    ];
    lines.extend(steps.iter().map(run));
    lines.join("\n") + "\n"
}

/// The line that runs a script of the folder.
fn run((folder, script, _): &ContextFile) -> String {
    let mount = format!("--mount=type=bind,source={folder},target={MOUNT}");
    format!(r#"RUN {mount} ["/bin/bash", "-l", "{MOUNT}/{script}"]"#)
}

/// What a build says when `script` failed. Its name alone is also in the part of the Dockerfile that is printed when the step
/// before it fails.
pub(super) fn names_script(script: &str) -> String {
    format!("{MOUNT}/{script}\" did not complete")
}

/// The right to have such a folder.
pub(super) struct Turn {
    files: Arc<dyn Os>,
    state: PathBuf,
    _lock: FileLock,
}

impl Turn {
    /// Takes it, and removes the folders that a killed kinhin left in `state`.
    pub(super) fn take(files: Arc<dyn Os>, state: &Path, log: &Log) -> Result<Self, ImageError> {
        create_private_directory(&*files, state).map_err(ImageError::ContainerFiles)?;
        let lock = FileLock::acquire(&*files, &state.join(LOCK), IfHeld::Fail);
        let lock = lock.map_err(|error| match error.kind() {
            ErrorKind::WouldBlock => ImageError::ContainerWorkHeld,
            _ => ImageError::ContainerFiles(error.into()),
        })?;
        let turn = Self {
            files,
            // Before 1.5.0 `container build` leaves out what lies behind a link, and says nothing.
            state: state.canonicalize().unwrap_or(state.to_owned()),
            _lock: lock,
        };
        turn.sweep(log);
        Ok(turn)
    }

    fn sweep(&self, log: &Log) {
        let found = self.files.read_dir(&self.state).unwrap_or_default();
        for name in found.iter().filter(|name| name.to_string_lossy().starts_with(PREFIX)) {
            if let Err(error) = self.files.remove_dir_all(&self.state.join(name)) {
                let name = name.display();
                let text = format!("removing {name}, which a bake left behind, failed: {error}");
                log.warn(COMPONENT, &text);
            }
        }
    }

    /// A new folder with `files`. It goes when it is dropped.
    pub(super) fn write(&self, files: &[ContextFile]) -> Result<TempDir, ImageError> {
        // Not in the usual folder for temporary files, which others can write to.
        let folder = tempfile::Builder::new().prefix(PREFIX).tempdir_in(&self.state);
        let folder = folder.map_err(|error| ImageError::ContainerFiles(error.into()))?;
        for (place, name, content) in files {
            let place = folder.path().join(place);
            create_private_directory(&*self.files, &place)
                .and_then(|()| write_private_file(&*self.files, content, &place.join(name)))
                .map_err(ImageError::ContainerFiles)?;
        }
        Ok(folder)
    }
}
