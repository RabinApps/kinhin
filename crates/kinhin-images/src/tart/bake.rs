//! One bake: a scratch VM, the scripts in it, and the image that it becomes. `ImagePreparer.swift`.
//!
//! The scripts go over SSH and standard input: the user's may hold a token, and every user of the Mac can read arguments.

use std::collections::BTreeSet;
use std::path::PathBuf;
use std::time::Duration;

use kinhin_bootstrap::toolchains::{ToolchainsInstall, vm_cache_prefix};
use kinhin_bootstrap::vm_image::{VmSystem, prepare_script, toolchain_helper_script, user_script};
use kinhin_core::log::Log;
use kinhin_domain::{ForgeId, InstanceId, Runtime as _, Secret, ToolchainsConfig};
use kinhin_runtimes::ImageWork;
use tokio_util::sync::CancellationToken;

use super::{COMPONENT, TartBake, TartImages};
use crate::ImageError;
use crate::agents::{Guest, install_scripts};
use crate::script::ProvisionScript;
use crate::step::{failure, log_output};

/// How long the VM may take to say which system it has.
const PROBE: Duration = Duration::from_mins(1);
/// How long it may take to write everything to its disk.
const SYNC: Duration = Duration::from_mins(5);
/// What SSH says when it does not reach the VM at all.
const UNREACHED: [&str; 3] = ["no route to host", "operation timed out", "host is down"];

/// The user's script for each system. They are read before anything slow starts.
pub(super) struct Scripts {
    pub(super) macos: Option<UserScript>,
    pub(super) linux: Option<UserScript>,
}

impl Scripts {
    const fn of(&self, system: VmSystem) -> Option<&UserScript> {
        match system {
            VmSystem::MacOs => self.macos.as_ref(),
            VmSystem::Linux => self.linux.as_ref(),
        }
    }
}

/// A script that can be a part of another one.
pub(super) struct UserScript {
    path: PathBuf,
    text: String,
}

impl TryFrom<ProvisionScript> for UserScript {
    type Error = ImageError;

    fn try_from(ProvisionScript { path, text }: ProvisionScript) -> Result<Self, ImageError> {
        match String::from_utf8(text) {
            Ok(text) if !text.contains('\0') => Ok(Self { path, text }),
            _ => Err(ImageError::ProvisionScript {
                path: path.display().to_string(),
                why: "it is not a text".to_owned(),
            }),
        }
    }
}

/// What goes into the scratch VM besides the toolchains.
pub(super) enum Rest<'a> {
    /// All that an image needs, over its base: the runner agents and the user's script.
    All {
        scripts: &'a Scripts,
        forges: &'a BTreeSet<ForgeId>,
    },
    /// Nothing: the VM is a clone of the image itself.
    Nothing,
}

/// Everything one bake needs.
pub(super) struct Bake<'a> {
    pub(super) images: &'a TartImages,
    pub(super) work: &'a ImageWork<'a>,
    pub(super) order: &'a TartBake,
    /// What Tart calls the image that the VM is a clone of.
    pub(super) source: &'a str,
    pub(super) rest: Rest<'a>,
    pub(super) scratch: InstanceId,
}

impl Bake<'_> {
    /// Makes the image. Its scratch VM is gone afterwards, whatever happens.
    pub(super) async fn run(&self, cancel: &CancellationToken) -> Result<(), ImageError> {
        let made = self.make(cancel).await;
        // Also after a success, when it only forgets the VM, and after a failed start: Tart may have cloned it already.
        let removed = self.images.tart.teardown(&self.scratch).await;
        if let Err(error) = removed {
            let text = format!("removing scratch VM {} failed: {error}", self.scratch);
            self.log().warn(COMPONENT, &text);
        }
        match &made {
            Ok(()) => self
                .log()
                .info(COMPONENT, &format!("prepared image '{}' is ready", self.order.target)),
            Err(error) if error.is_cancelled() => {
                let text = "build cancelled — scratch VM removed; the previous image was not modified";
                self.log().info(COMPONENT, text);
            }
            Err(_) => {}
        }
        made
    }

    async fn make(&self, cancel: &CancellationToken) -> Result<(), ImageError> {
        if matches!(self.rest, Rest::All { .. }) {
            self.get_base(cancel).await?;
        }
        self.log().info(COMPONENT, "booting scratch VM");
        let cache = self.order.cache.as_deref();
        self.work.start(self.source, &self.scratch, cache, cancel).await?;
        let (address, key_problem) = self.work.connect(&self.scratch, cancel).await?;
        let vm = Vm { bake: self, address };
        let system = vm.system(key_problem.as_deref(), cancel).await?;

        if let Rest::All { forges, .. } = self.rest {
            self.log().info(COMPONENT, "installing runner agents");
            for script in self.agents(system, forges).await {
                vm.run("", &script, cancel).await?;
            }
        }
        if let Some(toolchains) = &self.order.toolchains {
            self.install(&vm, system, toolchains, cancel).await?;
        }
        if let Rest::All { scripts, .. } = self.rest {
            self.provision(&vm, scripts.of(system), cancel).await?;
        }
        // A VM is stopped like a machine that loses its power.
        vm.exec("could not write the image to its disk: ", "sync", SYNC, cancel)
            .await?;
        self.log()
            .info(COMPONENT, &format!("committing target image {}", self.order.target));
        Ok(self.work.keep_as(&self.scratch, &self.order.target).await?)
    }

    async fn install(
        &self,
        vm: &Vm<'_>,
        system: VmSystem,
        toolchains: &ToolchainsConfig,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        let (install, note) = match system {
            VmSystem::MacOs => (ToolchainsInstall::in_mac(toolchains), String::new()),
            VmSystem::Linux => {
                let install = ToolchainsInstall::in_vm(toolchains);
                let note = format!(" ({} macOS-only entries skipped)", install.skipped.len());
                (install, note)
            }
        };
        let prefix = self.order.cache.as_ref().map(|_| vm_cache_prefix(toolchains));
        let prefix = prefix.unwrap_or_default();
        self.log()
            .info(COMPONENT, &format!("installing managed toolchains{note}"));
        let output = vm
            .run(
                "managed toolchain install failed: ",
                &format!("{prefix}{}", install.script),
                cancel,
            )
            .await?;
        log_output(&self.images.services, COMPONENT, "managed toolchain output", &output);
        Ok(())
    }

    async fn provision(
        &self,
        vm: &Vm<'_>,
        script: Option<&UserScript>,
        cancel: &CancellationToken,
    ) -> Result<(), ImageError> {
        let Some(script) = script else { return Ok(()) };
        let text = format!("running user provision script: {}", script.path.display());
        self.log().info(COMPONENT, &text);
        let what = "user provision script failed: ";
        let output = vm.run(what, &user_script(&script.text), cancel).await?;
        log_output(&self.images.services, COMPONENT, "provision script output", &output);
        Ok(())
    }

    async fn get_base(&self, cancel: &CancellationToken) -> Result<(), ImageError> {
        let source = self.source;
        if self.order.base.is_local() {
            let text = format!("source {source} is a VM on this Mac — nothing to download");
            self.log().info(COMPONENT, &text);
            return Ok(());
        }
        let text = format!("ensuring base image {source} is present (this can download gigabytes once)");
        self.log().info(COMPONENT, &text);
        Ok(self.work.pull(source, &*self.images.bench.clock, cancel).await?)
    }

    /// What every image gets, one script after the other.
    async fn agents(&self, system: VmSystem, forges: &BTreeSet<ForgeId>) -> Vec<String> {
        let feeds = &self.images.bench.feeds;
        let mut scripts = vec![prepare_script(system)];
        scripts.extend(install_scripts(forges, Guest::Vm(system), COMPONENT, feeds, self.log()).await);
        if system == VmSystem::Linux {
            scripts.push(toolchain_helper_script());
        }
        scripts
    }

    const fn log(&self) -> &Log {
        &self.images.services.log
    }
}

/// The scratch VM, which can be reached.
struct Vm<'a> {
    bake: &'a Bake<'a>,
    address: String,
}

impl Vm<'_> {
    /// Asks for its system. It is the first thing that goes over SSH, so `key_problem` is the likely reason of a failure.
    async fn system(&self, key_problem: Option<&str>, cancel: &CancellationToken) -> Result<VmSystem, ImageError> {
        let what = "could not detect the guest OS (`uname -s` failed): ";
        let answer = self.exec(what, "uname -s", PROBE, cancel).await;
        let answer = answer.map_err(|error| match (error, key_problem) {
            (ImageError::VmProvisioning(why), Some(problem)) => ImageError::VmProvisioning(format!(
                "{why}. kinhin also could not install its SSH key in the VM through `tart exec`: {problem}"
            )),
            (error, _) => error,
        })?;
        // A guess would put the wrong programs into the image.
        VmSystem::from_uname(&answer).ok_or_else(|| {
            let text = format!(
                "unrecognized `uname -s` output: \"{}\" — cannot decide between macOS and Linux agents",
                self.bake.images.services.redactor.tail(answer.trim(), 100)
            );
            ImageError::VmProvisioning(text)
        })
    }

    /// Runs a step that may take as long as the config says.
    async fn run(&self, what: &str, script: &str, cancel: &CancellationToken) -> Result<String, ImageError> {
        self.exec(what, script, self.bake.order.step_timeout, cancel).await
    }

    /// Runs `script`. `what` begins the error.
    async fn exec(
        &self,
        what: &str,
        script: &str,
        limit: Duration,
        cancel: &CancellationToken,
    ) -> Result<String, ImageError> {
        let Bake { images, scratch, .. } = self.bake;
        // The shell reads the script from standard input. As a whole, so that no command in it reads the rest.
        let script = Secret::new(format!("{{\n{script}\n}} </dev/null\n"));
        let address = Some(self.address.as_str());
        let ran = images.tart.exec_registration(scratch, address, script, limit, cancel);
        let result = ran.await?;
        if result.succeeded() {
            return Ok(result.stdout);
        }
        let why = failure(&images.services, &result, limit);
        let said = why.to_lowercase();
        // 255 is the status of SSH itself. A script may fail to reach something else.
        let is_unreached = result.exit_code == 255 && UNREACHED.iter().any(|text| said.contains(text));
        let hint = if is_unreached {
            " — the host could not reach the guest VM over its vnet interface. OrbStack or Docker Desktop's VPN interop \
             can re-route host↔VM traffic: stop it (or update it) and retry."
        } else {
            ""
        };
        Err(ImageError::VmProvisioning(format!("{what}{why}{hint}")))
    }
}
