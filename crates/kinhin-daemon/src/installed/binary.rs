//! Which program a service may run.

use std::path::Path;

use kinhin_core::os::Os;
use kinhin_core::paths::Platform;
use kinhin_domain::BuildKind;

use super::ServiceError;

/// The path by which a service runs the program at `executable`, which has no symbolic links left in it. The service runs
/// that path at every login, so the program has to stay there and stay this one.
///
/// # Errors
/// [`ServiceError::Refused`] for a program that will go away or is only for development.
pub fn service_binary(
    os: &dyn Os,
    platform: Platform,
    build: BuildKind,
    executable: &Path,
) -> Result<String, ServiceError> {
    let binary = stable_path(&executable.to_string_lossy());
    let refusal = if binary.contains("/_npx/") {
        format!(
            "refusing to install a daemon from the npx cache ({binary}), which npm may delete; install kinhin first (npx \
             kinhin, or npm i -g @kinhin/cli)"
        )
    } else if build == BuildKind::Debug {
        // It takes tokens and a `docker` from its environment, and the next build replaces it.
        let service = service_name(platform);
        format!("refusing to install {service} for a debug build ({binary}); install a release build")
    } else if is_on_a_volume_that_goes_away(os, platform, &binary) {
        format!(
            "refusing to install a daemon from a read-only volume ({binary}), such as a disk image; move kinhin.app to \
             Applications, open it from there and try again"
        )
    } else {
        return Ok(binary);
    };
    Err(ServiceError::Refused(refusal))
}

/// What runs the daemon at login on `platform`, in the words of that system.
const fn service_name(platform: Platform) -> &'static str {
    match platform {
        Platform::MacOs => "a LaunchAgent",
        Platform::Linux => "a systemd user unit",
        // Nothing installs one yet, and `InstalledDaemon` says so first.
        Platform::Windows => "a scheduled task",
    }
}

/// A disk image, or an app that macOS runs from where it was downloaded. Whoever mounts another image with the same name
/// would decide what runs. On Linux a read-only store such as that of Nix is there to stay.
fn is_on_a_volume_that_goes_away(os: &dyn Os, platform: Platform, binary: &str) -> bool {
    // A volume that does not say counts as one that can be written to: the next step then fails by itself.
    platform == Platform::MacOs && os.is_read_only_volume(Path::new(binary)).unwrap_or(false)
}

/// The folder of a version is gone after the next upgrade, so a service has to name the link that moves with it:
/// `opt/<formula>` of Homebrew, or `kinhin/current` of the install script. `Daemon.stableBinaryPath`.
pub(crate) fn stable_path(path: &str) -> String {
    let mut parts: Vec<&str> = path.split('/').collect();
    // …/Cellar/<formula>/<version>/… becomes …/opt/<formula>/…
    if let Some(cellar) = parts.iter().position(|part| *part == "Cellar") {
        let after = parts.split_off(cellar);
        match after.as_slice() {
            [_, formula, _, rest @ ..] if formula.starts_with("kinhin") && !rest.is_empty() => {
                parts.extend(["opt", formula]);
                parts.extend(rest);
            }
            _ => parts.extend(after),
        }
    }
    // …/kinhin/versions/<version>/kinhin becomes …/kinhin/current/kinhin
    if let [before @ .., "kinhin", "versions", _, program] = parts.as_slice() {
        let kept = before.iter().copied();
        parts = kept.chain(["kinhin", "current", program]).collect();
    }
    parts.join("/")
}

#[cfg(test)]
mod tests {
    use super::*;

    /// `DaemonRestartTests.testVersionedInstallFoldersBecomeTheLinkThatMoves`
    #[test]
    fn the_folder_of_a_version_becomes_the_link_that_moves() {
        for (path, expected) in [
            (
                "/opt/homebrew/Cellar/kinhin-cli/0.0.1-beta-10/bin/kinhin",
                "/opt/homebrew/opt/kinhin-cli/bin/kinhin",
            ),
            (
                "/Users/a/.local/share/kinhin/versions/0.0.1-beta-10/kinhin",
                "/Users/a/.local/share/kinhin/current/kinhin",
            ),
        ] {
            assert_eq!(stable_path(path), expected);
        }
        for path in [
            "/Applications/kinhin.app/Contents/Resources/bin/kinhin",
            "/opt/homebrew/Cellar/other/1.0/bin/kinhin",
            "/opt/homebrew/Cellar/kinhin-cli/1.0",
            "/srv/other/versions/1.0/kinhin",
            "kinhin",
        ] {
            assert_eq!(stable_path(path), path);
        }
    }
}
