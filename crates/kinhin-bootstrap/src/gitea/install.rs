//! Building `gitea-runner` into a Linux container image.

use kinhin_domain::LinuxPlatform;

use crate::RunnerVersion;
use crate::container::{prerequisites, verified_download};
use crate::quote::shell_quote;
use crate::template::render;

const INSTALL: &str = include_str!("../scripts/gitea/install.sh");
const CHECK_COMMIT: &str = include_str!("../scripts/gitea/check-commit.sh");
/// Added to the runner's `main` package.
const NODUMP_SOURCE: &str = include_str!("../scripts/gitea/nodump.go");

/// The Go that builds the runner. When a release needs a newer one, Go fetches it and checks it against the checksum
/// database.
const GO_VERSION: &str = "1.27.5";

/// The commit each known release tag names.
const COMMITS: [(&str, &str); 1] = [("3.5.0", "699a97fc8cbd58e1381717710a7431aac70893a3")];

/// The script that builds the runner of Gitea and Forgejo into a Linux container image, as root.
///
/// It builds from the release tag, with one file added: the process makes itself unreadable before it reads its
/// credential, which `isolation: strict` counts on. The released program is a static one, so nothing outside the process
/// can do that for it. Go is checked against its published digest, and a known release against its commit; a newer one
/// is trusted by its tag. Go and its caches stay in the toolchain cache when the bake mounts it, never in the image.
#[must_use]
pub fn gitea_runner_install_script(version: &RunnerVersion, platform: LinuxPlatform) -> String {
    let version = version.as_str();
    let arch = platform.gitea_runner_arch();
    let go_url = format!("https://dl.google.com/go/go{GO_VERSION}.linux-{arch}.tar.gz");
    let go_digest = format!(
        "curl --proto-redir '=https' --tlsv1.2 -fsSL {}",
        shell_quote(&format!("{go_url}.sha256"))
    );
    let check_commit = COMMITS
        .iter()
        .find(|(known, _)| *known == version)
        .map(|(_, commit)| render(CHECK_COMMIT, &[("version", version), ("commit", commit)]) + "\n");
    render(
        INSTALL,
        &[
            (
                "prerequisites",
                &prerequisites(&[("curl", "curl"), ("git", "git")], &[]),
            ),
            ("version", version),
            ("go", GO_VERSION),
            ("arch", arch),
            (
                "download_go",
                &verified_download(&go_url, "go.tar.gz", &go_digest).replace('\n', "\n    "),
            ),
            ("check_commit", &check_commit.unwrap_or_default()),
            ("nodump_source", NODUMP_SOURCE),
        ],
    )
}
