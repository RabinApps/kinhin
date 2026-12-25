//! Tart in the report: the rows of `SetupStatusComputer.swift` about it, and one about Softnet. They appear when the config
//! uses it.

use kinhin_config::Config;
use kinhin_domain::{IsolationMode, RuntimeHealth};
use kinhin_images::TartBase;
use kinhin_runtimes::NetworkOverlap;
use kinhin_schema::rpc::{DoctorReplyCheck, DoctorReplyTart, DoctorReplyTartBaseImage};

use super::check;
use crate::{TartFindings, TartImage};

/// Why macOS ends an old Tart at once.
const KILLED: &str = "Gatekeeper blocked the un-notarized binary (openai/homebrew-tools#27)";
const NOT_KNOWN: &str = "not a pre-configured image and no local VM named";
const SET_BASE: &str = "set base_image to a pre-configured image (macos-tahoe-base, ubuntu, …), a VM you created, or the \
                        full name of an image in a registry";

/// The rows for the VMs of `config`.
pub(crate) fn checks(config: &Config, found: &TartFindings) -> Vec<DoctorReplyCheck> {
    let mut checks = vec![program(config, found)];
    if found.health.is_ready() && !found.has_softnet && needs_softnet(config) {
        checks.push(check(
            "softnet",
            "Softnet installed",
            false,
            "not found, and isolation: strict and tart_softnet: true start no VM without it",
            Some("install_tart"),
        ));
    }
    checks.push(image(&config.image.name, found));
    checks.extend(base_image(config, found).map(base_check));
    checks.extend(found.named.iter().map(|(name, place)| named_image(name, *place)));
    checks
}

fn program(config: &Config, found: &TartFindings) -> DoctorReplyCheck {
    let installed = "Tart installed";
    match (&found.health, &found.blocked) {
        (RuntimeHealth::Ready, _) => check("tart", installed, true, "installed and launches", None),
        (RuntimeHealth::Missing { .. }, Some(why)) => check("tart", installed, false, why, None),
        // The runtime calls this Tart by another name.
        (RuntimeHealth::Missing { tool, .. }, None) if tool != "tart" => check(
            "tart-rollback",
            "Tart is killed on launch",
            false,
            "Gatekeeper blocked the un-notarized binary (openai/homebrew-tools#27) — reinstall from the OpenAI tap",
            Some("rollback_tart"),
        ),
        (RuntimeHealth::Missing { .. }, None) => {
            let has_containers = config.container.is_some() || config.docker.is_some();
            let detail = if has_containers {
                "not installed — only needed for macOS jobs"
            } else {
                "required to run macOS VMs"
            };
            check("tart", installed, false, detail, Some("install_tart"))
        }
        (RuntimeHealth::Broken(why), _) => {
            let detail = format!("{why} — reinstall from the OpenAI tap");
            check("tart", "Tart is not working", false, detail, Some("reinstall_tart"))
        }
        // It may work, so nothing offers to install it again.
        (RuntimeHealth::TimedOut(why), _) => check("tart", "Tart did not answer", false, why, None),
    }
}

/// The section `tart`: `tartSection` in `DoctorReportBuilder+Sections.swift`.
pub(super) fn section(found: &TartFindings) -> DoctorReplyTart {
    let (state, reason) = match (&found.health, &found.blocked) {
        (RuntimeHealth::Ready, _) => ("healthy", None),
        (RuntimeHealth::Missing { .. }, Some(why)) => ("missing", Some(why.clone())),
        (RuntimeHealth::Missing { tool, .. }, None) if tool != "tart" => ("killedOnLaunch", Some(KILLED.to_owned())),
        (RuntimeHealth::Missing { .. }, None) => ("missing", None),
        (RuntimeHealth::Broken(why), _) => ("broken", Some(why.clone())),
        (RuntimeHealth::TimedOut(why), _) => ("timedOut", Some(why.clone())),
    };
    let is_ready = found.health.is_ready();
    let has_repair = !is_ready && found.blocked.is_none() && !matches!(found.health, RuntimeHealth::TimedOut(_));
    // Swift has the commands of Homebrew here, which this one runs.
    let repair = has_repair.then(|| "kinhin setup repair tart".to_owned());
    DoctorReplyTart {
        ok: is_ready,
        reason,
        repair_commands: repair.into_iter().collect(),
        state: state.to_owned(),
    }
}

/// `base_image`, when the config names one and somebody could look: `tartBaseImageSection` in Swift.
pub(super) fn base_image(config: &Config, found: &TartFindings) -> Option<DoctorReplyTartBaseImage> {
    let name = config.image.base_image.as_ref()?;
    let place = found.base?;
    let base = TartBase::configured(Some(name));
    let (state, fix) = match place {
        _ if base.is_known() => ("known", None),
        TartImage::Local => ("local", None),
        TartImage::Registry => ("unknown", None),
        TartImage::Missing => ("unknown", Some(format!("{NOT_KNOWN} '{name}' — {SET_BASE}"))),
    };
    // Swift counts it as wrong, but anybody can publish an image.
    let is_foreign = state == "unknown" && fix.is_none();
    let foreign =
        is_foreign.then(|| "kinhin does not know this image: the next prepare shows if it is there".to_owned());
    let drift = base.drifts().then(|| {
        let reference = &base.reference;
        format!("tag is mutable ({reference}) — bakes may drift; pin a digest with `kinhin image digest {reference}`")
    });
    let warnings: Vec<_> = foreign.into_iter().chain(drift).collect();
    Some(DoctorReplyTartBaseImage {
        ok: fix.is_none(),
        fix,
        pinned: base.digest.is_some(),
        reference: name.clone(),
        state: state.to_owned(),
        warning: (!warnings.is_empty()).then(|| warnings.join(" · ")),
    })
}

/// The row about it: `baseImageCheck` in `SetupStatusComputer+Checks.swift`.
fn base_check(base: DoctorReplyTartBaseImage) -> DoctorReplyCheck {
    let reference = &base.reference;
    let detail = match (base.fix, base.state.as_str()) {
        (Some(fix), _) => format!("{reference} — {fix}"),
        (None, "local") => format!("starts from local VM {reference}"),
        (None, _) => format!("starts from the image {reference}"),
    };
    let detail = base
        .warning
        .map_or(detail.clone(), |warning| format!("{detail} · {warning}"));
    check(
        "base-image",
        "Base image",
        base.ok,
        detail,
        (!base.ok).then_some("fix_base_image"),
    )
}

/// Softnet, which keeps VMs off the network of the Mac.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) struct Softnet {
    /// Every VM boots behind it.
    pub(super) is_everywhere: bool,
    /// Some VM has to.
    pub(super) is_needed: bool,
    pub(super) is_installed: bool,
}

pub(super) fn softnet(config: &Config, found: &TartFindings) -> Softnet {
    let mut modes = config.accounts.iter().map(|account| config.required_isolation(account));
    Softnet {
        is_everywhere: config.guest.softnet || modes.all(|mode| mode == IsolationMode::Strict),
        is_needed: needs_softnet(config),
        is_installed: found.has_softnet,
    }
}

/// Whether some VM has to be kept off the network of the Mac.
fn needs_softnet(config: &Config) -> bool {
    let mut modes = config.accounts.iter().map(|account| config.required_isolation(account));
    config.guest.softnet || modes.any(|mode| mode == IsolationMode::Strict)
}

/// The addresses that VMs share with another network of this Mac, when some VM is not kept off it.
pub(crate) fn network_warnings(config: &Config, found: &TartFindings) -> Vec<String> {
    let modes = config.accounts.iter().map(|account| config.required_isolation(account));
    let is_open = !config.guest.softnet && modes.into_iter().any(|mode| mode != IsolationMode::Strict);
    let overlaps = found.overlaps.iter().filter(|_| is_open);
    let warning = |overlap: &NetworkOverlap| {
        format!(
            "the VM network {} has addresses of {}, so devices there may not be reached while VMs run: set tart_softnet: \
             true, which gives each Tart VM a network of its own",
            overlap.vms, overlap.other
        )
    };
    overlaps.map(warning).collect()
}

fn image(name: &str, found: &TartFindings) -> DoctorReplyCheck {
    let (is_there, detail) = match &found.image {
        None if matches!(found.health, RuntimeHealth::Missing { .. }) => {
            (false, "run after tart is installed".to_owned())
        }
        None => (false, "could not launch tart".to_owned()),
        Some(Ok(TartImage::Local)) => (true, format!("image '{name}' found")),
        Some(Ok(TartImage::Registry)) => (
            true,
            format!("image '{name}' comes from its registry with the first VM"),
        ),
        Some(Ok(TartImage::Missing)) => (false, missing_image(name)),
        Some(Err(why)) => (false, format!("could not look for image '{name}': {why}")),
    };
    let action = (!is_there).then_some("prepare_image");
    check("image", "Runner image prepared", is_there, detail, action)
}

/// A row for one of `images:`. No action makes it: the one for the image of the VMs makes another.
fn named_image(name: &str, place: TartImage) -> DoctorReplyCheck {
    let is_there = place != TartImage::Missing;
    let detail = match place {
        TartImage::Local => format!("image '{name}' found"),
        TartImage::Registry => format!("image '{name}' comes from its registry with the first VM"),
        TartImage::Missing => format!(
            "image '{name}' not local yet, so the jobs with its labels wait; make it with `kinhin image prepare --image \
             {name}`"
        ),
    };
    check(
        &format!("image-{name}"),
        "Runner image prepared",
        is_there,
        detail,
        None,
    )
}

/// What is wrong with the image `name` when it is nowhere.
pub(crate) fn missing_image(name: &str) -> String {
    format!(
        "image '{name}' not local yet; make it with `kinhin image prepare`, or set `image:` to one that `tart list` shows"
    )
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::doctor::tests::{apple_config, tart_found};

    type Row = (String, bool, String, Option<String>);

    fn rows(more: &str, found: &TartFindings) -> Vec<Row> {
        let rows = checks(&apple_config(&format!("image: base\n{more}")), found).into_iter();
        rows.map(|row| (row.id, row.ok, row.detail, row.action)).collect()
    }

    fn row(id: &str, ok: bool, detail: &str, action: Option<&str>) -> Row {
        (id.to_owned(), ok, detail.to_owned(), action.map(str::to_owned))
    }

    fn unhealthy(health: RuntimeHealth) -> TartFindings {
        TartFindings {
            health,
            image: None,
            ..tart_found()
        }
    }

    fn missing(tool: &str) -> TartFindings {
        unhealthy(RuntimeHealth::Missing {
            tool: tool.to_owned(),
            fix: "install it".to_owned(),
        })
    }

    /// `SetupStatusComputerTests`
    #[test]
    fn a_tart_that_does_not_work_says_why() {
        let good = row("tart", true, "installed and launches", None);
        let image = row("image", true, "image 'base' found", None);
        assert_eq!(rows("", &tart_found()), [good, image]);

        let (install, prepare) = (Some("install_tart"), Some("prepare_image"));
        let later = row("image", false, "run after tart is installed", prepare);
        let blocked = TartFindings {
            blocked: Some("too old".to_owned()),
            ..missing("tart")
        };
        let killed = "Gatekeeper blocked the un-notarized binary (openai/homebrew-tools#27) — reinstall from the OpenAI \
                      tap";
        for (more, found, first) in [
            (
                "",
                &missing("tart"),
                row("tart", false, "required to run macOS VMs", install),
            ),
            (
                "docker: {image: runner}\nruntimes: {default: tart}",
                &missing("tart"),
                row("tart", false, "not installed — only needed for macOS jobs", install),
            ),
            ("", &blocked, row("tart", false, "too old", None)),
            (
                "",
                &missing("tart (notarization rollback)"),
                row("tart-rollback", false, killed, Some("rollback_tart")),
            ),
        ] {
            assert_eq!(rows(more, found), [first, later.clone()]);
        }
        let why = "it crashed — reinstall from the OpenAI tap";
        for (health, first) in [
            (
                RuntimeHealth::Broken("it crashed".to_owned()),
                row("tart", false, why, Some("reinstall_tart")),
            ),
            (
                RuntimeHealth::TimedOut("it is slow".to_owned()),
                row("tart", false, "it is slow", None),
            ),
        ] {
            let image = row("image", false, "could not launch tart", prepare);
            assert_eq!(rows("", &unhealthy(health)), [first, image]);
        }
    }

    #[test]
    fn a_network_of_vms_that_another_one_shares_is_told_when_softnet_would_help() {
        let overlap = NetworkOverlap {
            vms: "192.168.68.0/24 (bridge100)".to_owned(),
            other: "192.168.68.0/24 (en0)".to_owned(),
        };
        let shared = TartFindings {
            overlaps: vec![overlap],
            ..tart_found()
        };
        let warnings = |more, found| network_warnings(&apple_config(more), found);
        let told = warnings("isolation: shared", &shared);
        assert_eq!(
            told,
            [
                "the VM network 192.168.68.0/24 (bridge100) has addresses of 192.168.68.0/24 (en0), so devices there may \
                 not be reached while VMs run: set tart_softnet: true, which gives each Tart VM a network of its own"
            ]
        );
        for more in ["", "isolation: strict", "isolation: shared\ntart_softnet: true"] {
            assert_eq!(warnings(more, &shared), [""; 0], "{more}");
        }
        assert_eq!(warnings("isolation: shared", &tart_found()), [""; 0]);
    }

    #[test]
    fn a_vm_needs_its_image_and_often_softnet() {
        let last = |image| {
            let found = TartFindings {
                image: Some(image),
                ..tart_found()
            };
            rows("", &found).remove(1)
        };
        let far = "image 'base' comes from its registry with the first VM";
        assert_eq!(last(Ok(TartImage::Registry)), row("image", true, far, None));
        let (_, is_there, detail, action) = last(Ok(TartImage::Missing));
        assert!(
            !is_there && detail.starts_with("image 'base' not local yet; make it with `kinhin image prepare`"),
            "{detail}"
        );
        assert_eq!(action.as_deref(), Some("prepare_image"));
        let unknown = "could not look for image 'base': denied";
        assert_eq!(last(Err("denied".to_owned())).2, unknown);

        let found = TartFindings {
            named: [
                ("ghcr.io/a/b", TartImage::Registry),
                ("linux", TartImage::Local),
                ("xcode", TartImage::Missing),
            ]
            .map(|(name, place)| (name.to_owned(), place))
            .into(),
            ..tart_found()
        };
        let missing = "image 'xcode' not local yet, so the jobs with its labels wait; make it with `kinhin image \
                       prepare --image xcode`";
        let far = "image 'ghcr.io/a/b' comes from its registry with the first VM";
        assert_eq!(
            rows("", &found).split_off(2),
            [
                row("image-ghcr.io/a/b", true, far, None),
                row("image-linux", true, "image 'linux' found", None),
                row("image-xcode", false, missing, None)
            ]
        );

        let bare = TartFindings {
            has_softnet: false,
            ..tart_found()
        };
        let ids = |more| rows(more, &bare).into_iter().map(|row| row.0).collect::<Vec<_>>();
        assert_eq!(ids(""), ["tart", "softnet", "image"]);
        assert_eq!(ids("isolation: shared"), ["tart", "image"]);
        assert_eq!(
            ids("isolation: shared\ntart_softnet: true"),
            ["tart", "softnet", "image"]
        );
    }
}
