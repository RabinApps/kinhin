//! What runs the containers, and the known container escapes it still has. Ported from `DockerVersions.swift`.

use std::time::Duration;

use kinhin_domain::RuntimeError;
use serde::Deserialize;
use tokio_util::sync::CancellationToken;

use crate::tool::Tool;

/// The versions `docker version` reports for the daemon. One that is missing or that kinhin cannot read is never a
/// warning.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct DockerVersions {
    /// Docker Desktop's (`4.101.0`); `None` with another provider, or when it cannot be read.
    pub desktop: Option<String>,
    /// The daemon's runc (`1.3.3`, `1.3.3-0ubuntu1~24.04.3`); `None` when it names none.
    pub runc: Option<String>,
}

/// Docker Desktop releases that fixed a way out of a container, oldest first
/// (<https://docs.docker.com/security/security-announcements/>).
const DESKTOP_FIXES: [(Release, &str); 2] = [
    (
        Release::new(4, 44, 3),
        "CVE-2025-9074: a container can control the Docker Engine and reach files on the host",
    ),
    (
        Release::new(4, 71, 0),
        "CVE-2026-5817 and CVE-2026-5843: a container can run code on the host through Docker Model Runner",
    ),
];

/// The runc releases that fixed the escapes of November 2025 (GHSA-9493-h29p-rfm2, GHSA-qw9x-cqr3-wc7r,
/// GHSA-cgrx-mc8f-2prm), each for its own line. Lines before 1.2 got none. The later GHSA-g2c3-j8g3-7gpw is left out: it
/// needs a container to be checkpointed and restored, which kinhin never does.
const OLDEST_RUNC_FIX: Release = Release::new(1, 2, 8);
const LATER_RUNC_FIXES: [Release; 2] = [
    Release::new(1, 3, 3),
    Release {
        candidate: 3,
        ..Release::new(1, 4, 0)
    },
];

impl DockerVersions {
    /// Asks the daemon.
    pub(super) async fn ask(tool: &Tool) -> Result<Option<Self>, RuntimeError> {
        let command = tool.command(["version", "--format", "{{json .Server}}"], Duration::from_secs(20));
        let result = tool.run(&command, &CancellationToken::new()).await?;
        let result = tool.require(result, "docker: reading the daemon's versions")?;
        Ok(Self::parse(&result.stdout))
    }

    fn parse(server: &str) -> Option<Self> {
        // Output in another shape says nothing about the versions, so there is nothing to report.
        let server: Server = serde_json::from_str::<Option<Server>>(server).ok()??;
        let platform = server.platform.and_then(|platform| platform.name);
        let mut components = server.components.unwrap_or_default().into_iter();
        let runc = components.find(|component| component.name.as_deref() == Some("runc"));
        Some(Self {
            desktop: platform.as_deref().and_then(desktop_version),
            runc: runc
                .and_then(|component| component.version)
                .filter(|version| !version.is_empty()),
        })
    }

    /// The doctor's line: "Docker Desktop 4.101.0, runc 1.5.3".
    #[must_use]
    pub fn summary(&self) -> String {
        let desktop = self
            .desktop
            .as_ref()
            .map(|version| format!("Docker Desktop {version}, "));
        let runc = self.runc.as_deref().unwrap_or("version unknown");
        format!("{}runc {runc}", desktop.unwrap_or_default())
    }

    /// One warning per component with an escape that is publicly fixed. Empty when there is none, or nothing is known.
    #[must_use]
    pub fn warnings(&self) -> Vec<String> {
        [self.desktop_warning(), self.runc_warning()]
            .into_iter()
            .flatten()
            .collect()
    }

    fn desktop_warning(&self) -> Option<String> {
        let desktop = self.desktop.as_ref()?;
        let (installed, _) = Release::parse(desktop)?;
        let open: Vec<_> = DESKTOP_FIXES.iter().filter(|(fixed, _)| installed < *fixed).collect();
        let (
            Release {
                major, minor, patch, ..
            },
            _,
        ) = open.last()?;
        let problems: Vec<_> = open.iter().map(|(_, problem)| *problem).collect();
        Some(format!(
            "Docker Desktop {desktop} has known container escapes ({}): update it to {major}.{minor}.{patch} or later \
             (docs/isolation.md#runtime-versions)",
            problems.join("; ")
        ))
    }

    fn runc_warning(&self) -> Option<String> {
        let runc = self.runc.as_ref()?;
        let (installed, has_suffix) = Release::parse(runc)?;
        if !has_known_escape(installed) {
            return None;
        }
        let update = if self.desktop.is_some() {
            "update Docker Desktop"
        } else {
            "update Docker Engine, or the app that provides it"
        };
        let backport = if has_suffix {
            ". Your distribution may have fixed this version itself: check its security notices"
        } else {
            ""
        };
        Some(format!(
            "runc {runc} has known container escapes (CVE-2025-31133, CVE-2025-52565, CVE-2025-52881), fixed in 1.2.8, \
             1.3.3 and 1.4.0: {update}{backport} (docs/isolation.md#runtime-versions)"
        ))
    }
}

fn has_known_escape(runc: Release) -> bool {
    let is_same_line = |fix: &&Release| (fix.major, fix.minor) == (runc.major, runc.minor);
    let fix = LATER_RUNC_FIXES.iter().find(is_same_line).unwrap_or(&OLDEST_RUNC_FIX);
    runc < *fix
}

/// The version in "Docker Desktop 4.101.0 (247714)".
fn desktop_version(platform: &str) -> Option<String> {
    let mut after = platform.split("Docker Desktop ").skip(1);
    after.find_map(|rest| {
        let version = rest.strip_prefix('v').unwrap_or(rest).split_whitespace().next()?;
        version
            .starts_with(|first: char| first.is_ascii_digit())
            .then(|| version.to_owned())
    })
}

/// `docker version --format '{{json .Server}}'`.
#[derive(Deserialize)]
#[serde(rename_all = "PascalCase")]
struct Server {
    platform: Option<Platform>,
    components: Option<Vec<Component>>,
}

#[derive(Deserialize)]
#[serde(rename_all = "PascalCase")]
struct Platform {
    name: Option<String>,
}

#[derive(Deserialize)]
#[serde(rename_all = "PascalCase")]
struct Component {
    name: Option<String>,
    version: Option<String>,
}

/// `X.Y.Z` or `X.Y.Z-rc.N`, ordered by age.
#[derive(Clone, Copy, PartialEq, Eq, PartialOrd, Ord)]
struct Release {
    major: u64,
    minor: u64,
    patch: u64,
    /// The number of the release candidate. The final release comes after all of them.
    candidate: u64,
}

impl Release {
    const fn new(major: u64, minor: u64, patch: u64) -> Self {
        Self {
            major,
            minor,
            patch,
            candidate: u64::MAX,
        }
    }

    /// Reads a version with an optional `v` in front, and whether more follows it, as in a distribution's package
    /// version.
    fn parse(text: &str) -> Option<(Self, bool)> {
        let text = text.strip_prefix('v').unwrap_or(text);
        let (major, rest) = number(text)?;
        let (minor, rest) = number(rest.strip_prefix('.')?)?;
        let (patch, rest) = number(rest.strip_prefix('.')?)?;
        let candidate = rest
            .strip_prefix("-rc")
            .and_then(|rest| number(rest.strip_prefix('.').unwrap_or(rest)));
        let (candidate, rest) = candidate.unwrap_or((u64::MAX, rest));
        let release = Self {
            candidate,
            ..Self::new(major, minor, patch)
        };
        Some((release, !rest.is_empty()))
    }
}

/// The number `text` starts with, and what follows it.
fn number(text: &str) -> Option<(u64, &str)> {
    let end = text
        .find(|character: char| !character.is_ascii_digit())
        .unwrap_or(text.len());
    let (digits, rest) = text.split_at(end);
    Some((digits.parse().ok()?, rest))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn warnings(desktop: Option<&str>, runc: Option<&str>) -> Vec<String> {
        DockerVersions {
            desktop: desktop.map(str::to_owned),
            runc: runc.map(str::to_owned),
        }
        .warnings()
    }

    // DockerVersionsTests.testRuncBeforeItsLinesFixIsWarnedAbout
    #[test]
    fn a_runc_from_before_its_lines_fix_is_warned_about() {
        for version in [
            "1.0.0-rc93",
            "1.1.12",
            "v1.1.15",
            "1.2.7",
            "1.3.0-rc.1",
            "1.3.2",
            "1.4.0-rc.1",
            "1.4.0-rc.2",
        ] {
            assert_eq!(
                warnings(None, Some(version)),
                [format!(
                    "runc {version} has known container escapes (CVE-2025-31133, CVE-2025-52565, CVE-2025-52881), fixed in \
                     1.2.8, 1.3.3 and 1.4.0: update Docker Engine, or the app that provides it \
                     (docs/isolation.md#runtime-versions)"
                )]
            );
        }
    }

    // DockerVersionsTests.testFixedRuncIsNotWarnedAbout and testUnknownAndMissingVersionsAreNotWarnedAbout
    #[test]
    fn a_fixed_or_unreadable_version_is_not_warned_about() {
        for version in [
            "1.2.8",
            "1.2.9",
            "1.3.3",
            "v1.3.3",
            "1.3.10",
            "1.4.0-rc.3",
            "1.4.0",
            "1.5.3",
            "2.0.0",
        ] {
            assert_eq!(warnings(None, Some(version)), [""; 0], "{version}");
        }
        for version in [
            "",
            "unknown",
            "dev",
            "1",
            "1.2",
            "1.x.0",
            "1.2.x",
            "99999999999999999999.1.1",
        ] {
            assert_eq!(warnings(Some(version), Some(version)), [""; 0], "{version}");
        }
        assert_eq!(warnings(None, None), [""; 0]);
    }

    // DockerVersionsTests.testADistributionsVersionSaysTheFixMayBeBackported
    #[test]
    fn a_distributions_version_may_have_the_fix() {
        let says_so = |version| {
            let found = warnings(None, Some(version));
            found.iter().any(|one| {
                one.contains(
                    "provides it. Your distribution may have fixed this version itself: check its security notices (",
                )
            })
        };
        for version in ["1.1.12-0ubuntu3.1", "1.1.5+ds1", "1.1.5-rc.2~deb1", "1.1.5-rcx"] {
            assert!(says_so(version), "{version}");
        }
        assert!(!says_so("1.1.12"));
        assert_eq!(warnings(None, Some("1.3.3-0ubuntu1~24.04.3")), [""; 0]);
    }

    // DockerVersionsTests.testDockerDesktopNamesOnlyTheEscapesItStillHas
    #[test]
    fn docker_desktop_names_only_the_escapes_it_still_has() {
        let (engine, model_runner) = (DESKTOP_FIXES[0].1, DESKTOP_FIXES[1].1);
        assert_eq!(
            warnings(Some("4.44.2"), None),
            [format!(
                "Docker Desktop 4.44.2 has known container escapes ({engine}; {model_runner}): update it to 4.71.0 or later \
                 (docs/isolation.md#runtime-versions)"
            )]
        );
        let newer = warnings(Some("4.44.3"), None);
        assert!(
            !newer[0].contains(engine) && newer[0].contains(model_runner),
            "{newer:?}"
        );
        assert_eq!(warnings(Some("4.71.0"), None), [""; 0]);
        assert_eq!(warnings(Some("4.101.0"), None), [""; 0], "4.101 is newer than 4.71");
    }

    // DockerVersionsTests.testOldRuncInsideDockerDesktopIsFixedByUpdatingDesktop
    #[test]
    fn an_old_runc_inside_docker_desktop_is_fixed_by_updating_that() {
        let found = warnings(Some("4.80.0"), Some("1.3.2"));
        assert_eq!(found.len(), 1);
        assert!(found[0].contains("1.4.0: update Docker Desktop (docs"), "{found:?}");
    }

    // DockerVersionsTests, "Probe"
    #[test]
    fn the_daemons_answer_is_read_as_far_as_it_is_known() {
        let versions = |desktop: Option<&str>, runc: Option<&str>| {
            Some(DockerVersions {
                desktop: desktop.map(str::to_owned),
                runc: runc.map(str::to_owned),
            })
        };
        let desktop = r#"{"Platform":{"Name":"Docker Desktop 4.101.0 (247714)"},"Version":"29.10.1","Components":[
            {"Name":"Engine","Version":"29.10.1","Details":{"Arch":"arm64"}},
            {"Name":"runc","Version":"1.5.3","Details":{"GitCommit":"v1.5.3-0-g46365c62"}}]}"#;
        let crun =
            r#"{"Platform":{"Name":"Docker Engine - Community"},"Components":[{"Name":"crun","Version":"1.20"}]}"#;
        for (answer, expected) in [
            (desktop, versions(Some("4.101.0"), Some("1.5.3"))),
            (crun, versions(None, None)),
            ("{}", versions(None, None)),
            (
                r#"{"Platform":{"Name":"Docker Desktop v4.1.0"}}"#,
                versions(Some("4.1.0"), None),
            ),
            (r#"{"Platform":{"Name":"Docker Desktop beta"}}"#, versions(None, None)),
            (r#"{"Platform":{"Name":"Docker Desktop "}}"#, versions(None, None)),
            (r#"{"Components":[{"Name":"runc","Version":""}]}"#, versions(None, None)),
            (
                r#"{"Components":[{"Version":"1"},{"Name":"runc"}]}"#,
                versions(None, None),
            ),
            ("", None),
            ("null", None),
            ("<no value>", None),
            ("[]", None),
        ] {
            assert_eq!(DockerVersions::parse(answer), expected, "{answer}");
        }
        assert_eq!(
            versions(Some("4.101.0"), Some("1.5.3")).unwrap().summary(),
            "Docker Desktop 4.101.0, runc 1.5.3"
        );
        assert_eq!(versions(None, None).unwrap().summary(), "runc version unknown");
    }
}
