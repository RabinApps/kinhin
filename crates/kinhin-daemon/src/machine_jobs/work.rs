//! What each job does, with the parts that `kinhin setup repair` and `kinhin image prepare` use too.

use std::path::PathBuf;
use std::sync::Arc;

use kinhin_config::Config;
use kinhin_core::host;
use kinhin_core::storage::{StoragePlace, require_storage};
use kinhin_domain::RuntimeId;
use kinhin_features::sandbox::Sandbox;
use kinhin_features::tasks::{OneCommand, TaskRunner};
use kinhin_runtimes::ContainerStart;
use kinhin_schema::rpc::MachineJobKind;
use tokio_util::sync::CancellationToken;

use super::output::OutputWriter;
use super::reset::Erasure;
use super::video::VideoBuild;
use super::workflow::WorkflowTest;
use super::{Halt, JobOutput, SandboxPart, Subject, command, sandbox};
use crate::library::{SaveOrder, UseOrder};
use crate::tools::{ContainerSurvey, Installation};
use crate::workshop::{WantedContainers, container_of, usual_container};
use crate::{
    AppleBake, Client, ImageError, Images, InstallableTool, MachineJob, Refusal, TartBake, ToolInstallError,
    ToolInstaller, Workshop,
};

/// Work that can start: everything that can be known to be wrong was looked at.
pub(crate) struct Work {
    pub(crate) subject: Subject,
    pub(crate) output: Arc<JobOutput>,
    task: Task,
}

enum Task {
    Install(ToolInstaller, Installation),
    StartContainer(ToolInstaller, Box<ServiceStart>),
    Image(Box<Images>, ImageOrder),
    Sandbox(Box<Sandbox>, ToolInstaller),
    SandboxUsers,
    Command(Box<TaskRunner>, OneCommand),
    Reset(Box<Erasure>),
    Workflow(Box<WorkflowTest>),
    Video(Box<VideoBuild>),
    Save(Box<SaveOrder>),
    Use(Box<UseOrder>, bool),
}

/// The start of the service of Apple's `container`.
struct ServiceStart {
    workshop: Workshop,
    /// What says where it keeps everything.
    config: Option<Config>,
}

/// What makes an image.
enum ImageOrder {
    Docker,
    Vm(TartBake),
    Container(AppleBake),
}

impl Workshop {
    /// Finds out what `job` comes to on this machine, with the config as it is now. `daemon` reaches this daemon.
    ///
    /// # Errors
    /// Why it cannot be done here.
    pub(crate) async fn prepare(&self, job: MachineJob, daemon: &Client) -> Result<Work, Refusal> {
        let output = Arc::new(JobOutput::new(Arc::clone(&self.redactor)));
        match job {
            MachineJob::Install { tool, method } => self.install(output, tool, method.as_deref()).await,
            MachineJob::StartContainerService => self.start_container(output).await,
            MachineJob::PrepareImage { runtime, image } => self.make_image(output, runtime, image).await,
            MachineJob::InstallSandbox { part } => self.install_sandbox(output, part).await,
            MachineJob::RunCommand { arguments, timeout } => {
                let command = OneCommand::new(&arguments, timeout)?;
                let task = Task::Command(Box::new(self.task_runner()), command);
                Ok(Work::of(MachineJobKind::RunCommand, output, task))
            }
            MachineJob::Reset { scope, confirmation } => {
                let erasure = Erasure::plan(self, daemon, scope, confirmation.as_deref()).await?;
                let task = Task::Reset(Box::new(erasure));
                Ok(Work::of(MachineJobKind::Reset, output, task))
            }
            MachineJob::TestWorkflow { path, job } => {
                let task = Task::Workflow(Box::new(WorkflowTest::plan(self, path, job).await?));
                Ok(Work::of(MachineJobKind::TestWorkflow, output, task))
            }
            MachineJob::MakeVideo { repository, options } => {
                let task = Task::Video(Box::new(VideoBuild::plan(self, repository, *options).await?));
                Ok(Work::of(MachineJobKind::MakeVideo, output, task))
            }
            MachineJob::SaveLibraryImage(asked) => {
                let client = self.signed_in().await?;
                let workshop = self.clone();
                let order = SaveOrder {
                    workshop,
                    client,
                    asked: *asked,
                };
                Ok(Work::of(
                    MachineJobKind::SaveLibraryImage,
                    output,
                    Task::Save(Box::new(order)),
                ))
            }
            MachineJob::UseLibraryImage {
                asked,
                build,
                confirmation,
            } => {
                self.signed_in().await?;
                let order = UseOrder {
                    workshop: self.clone(),
                    asked: *asked,
                    confirmation,
                };
                let task = Task::Use(Box::new(order), build);
                Ok(Work::of(MachineJobKind::UseLibraryImage, output, task))
            }
            MachineJob::Unknown(kind) => Err(Refusal::new(not_there(&kind))),
        }
    }

    async fn install_sandbox(&self, output: Arc<JobOutput>, part: SandboxPart) -> Result<Work, Refusal> {
        let task = match part {
            SandboxPart::Engine => {
                let (installer, _) = self.installer(&output).await?;
                Task::Sandbox(Box::new(crate::tasks::sandbox(self)), installer)
            }
            SandboxPart::Users => Task::SandboxUsers,
        };
        Ok(Work::of(MachineJobKind::InstallSandbox, output, task))
    }

    /// What installs tools, with its output in `output`, and the config. Both come from the disk.
    async fn installer(&self, output: &Arc<JobOutput>) -> Result<(ToolInstaller, Option<Config>), Refusal> {
        let found = self.away(|workshop| (workshop.outside.tool_installer(), workshop.outline()));
        found.await.map(|(installer, config)| {
            let runner = output.of_commands(Arc::clone(&installer.runner));
            (ToolInstaller { runner, ..installer }, config)
        })
    }

    async fn install(
        &self,
        output: Arc<JobOutput>,
        tool: InstallableTool,
        method: Option<&str>,
    ) -> Result<Work, Refusal> {
        let (installer, _) = self.installer(&output).await?;
        let installation = installer.plan(tool, method)?;
        Ok(Work {
            subject: Subject {
                kind: MachineJobKind::Install,
                runtime: Some(tool.runtime()),
                image: None,
            },
            output,
            task: Task::Install(installer, installation),
        })
    }

    async fn start_container(&self, output: Arc<JobOutput>) -> Result<Work, Refusal> {
        let (installer, config) = self.installer(&output).await?;
        installer.require(InstallableTool::Container)?;
        Ok(Work {
            subject: Subject {
                kind: MachineJobKind::StartContainerService,
                runtime: Some(RuntimeId::AppleContainer),
                image: None,
            },
            output,
            task: Task::StartContainer(
                installer,
                Box::new(ServiceStart {
                    workshop: self.clone(),
                    config,
                }),
            ),
        })
    }

    pub(super) async fn make_image(
        &self,
        output: Arc<JobOutput>,
        runtime: RuntimeId,
        image: Option<String>,
    ) -> Result<Work, Refusal> {
        let watched = Self {
            outside: self.outside.watched(&output),
            ..self.clone()
        };
        let images = watched.images().await?;
        let (order, name) = order(&images, runtime, image.as_deref())?;
        Ok(Work {
            subject: Subject {
                kind: MachineJobKind::PrepareImage,
                runtime: Some(runtime),
                image: Some(name),
            },
            output,
            task: Task::Image(Box::new(images), order),
        })
    }
}

/// Which image of `images` is meant, and its name.
fn order(images: &Images, runtime: RuntimeId, name: Option<&str>) -> Result<(ImageOrder, String), Refusal> {
    let is_here = images.runtimes().contains(&runtime);
    let is_meant = |target: &str| name.is_none_or(|name| name == target);
    let found = match runtime {
        RuntimeId::Tart if is_here => {
            let mut all = [&images.vm].into_iter().chain(&images.other_vms);
            let vm = all.find(|bake| is_meant(&bake.target));
            vm.map(|bake| (ImageOrder::Vm(bake.clone()), bake.target.clone()))
        }
        RuntimeId::Docker => {
            let target = &images.bake.target;
            is_meant(target).then(|| (ImageOrder::Docker, target.clone()))
        }
        RuntimeId::AppleContainer if is_here => {
            let mut all = images.containers.clone();
            if all.is_empty() {
                all.push(images.container_bake(&usual_container().section.image));
            }
            let bake = all.into_iter().find(|bake| is_meant(&bake.linux.target));
            bake.map(|bake| {
                let name = bake.linux.target.clone();
                (ImageOrder::Container(bake), name)
            })
        }
        _ => {
            let text = format!("this kinhin makes no images for {} on this machine", runtime.as_str());
            return Err(Refusal::new(text));
        }
    };
    found.ok_or_else(|| {
        let (name, runtime) = (name.unwrap_or_default(), runtime.as_str());
        Refusal::new(format!("the config has no image '{name}' for {runtime}"))
    })
}

/// Why this version does no work of this `kind`.
fn not_there(kind: &str) -> String {
    format!("this version of kinhin has no job '{kind}': it does not know such work")
}

impl Work {
    /// Work that is about no runtime.
    const fn of(kind: MachineJobKind, output: Arc<JobOutput>, task: Task) -> Self {
        let subject = Subject {
            kind,
            runtime: None,
            image: None,
        };
        Self { subject, output, task }
    }

    /// Does it.
    pub(crate) async fn carry_out(self, cancel: CancellationToken) -> Result<(), Halt> {
        let output = self.output;
        match self.task {
            Task::Install(installer, installation) => {
                let mut say = |line: &str| output.say(line);
                let done = installer.carry_out(&installation, &cancel, &mut say).await;
                done.map_err(|error| halt(&error, installation.command))
            }
            Task::StartContainer(installer, start) => start.carry_out(&installer, &output, &cancel).await,
            Task::Image(images, order) => {
                let made = match &order {
                    ImageOrder::Docker => Box::pin(images.prepare(&images.bake, &cancel)).await,
                    ImageOrder::Container(bake) => Box::pin(images.prepare_container(bake, &cancel)).await,
                    ImageOrder::Vm(bake) => Box::pin(images.prepare_vm(bake, &cancel)).await,
                };
                made.map_err(|error| not_made(&error))?;
                output.say("the image is ready");
                Ok(())
            }
            Task::Sandbox(it, installer) => {
                let look = || {
                    let sandbox = it.clone();
                    async move { sandbox.status().await }
                };
                Box::pin(sandbox::install_engine(look, &installer, &output, &cancel)).await
            }
            Task::SandboxUsers => Err(sandbox::install_users(host::OS)),
            Task::Command(runner, asked) => {
                let mut writer = OutputWriter::new(&output);
                let mut on_text = command::show(&mut writer);
                let ended = Box::pin(runner.run_command(&asked, &cancel, &mut on_text)).await;
                drop(on_text);
                writer.finish();
                ended.map_err(Halt::from)
            }
            Task::Reset(erasure) => Box::pin(erasure.carry_out(&output, &cancel)).await,
            Task::Workflow(test) => Box::pin(test.carry_out(&output, &cancel)).await,
            Task::Save(order) => Box::pin(order.run(&output, &cancel)).await,
            Task::Use(order, build) => Box::pin(order.run(build, &output, &cancel)).await,
            Task::Video(build) => Box::pin(build.carry_out(&output, &cancel)).await,
        }
    }
}

impl ServiceStart {
    async fn carry_out(
        &self,
        installer: &ToolInstaller,
        output: &JobOutput,
        cancel: &CancellationToken,
    ) -> Result<(), Halt> {
        let root = self.require_root().await?;
        let ContainerStart { words, line } = ContainerStart::new(root.as_deref());
        output.say(&line);
        let started = installer.run_words(&words, cancel).await;
        started.map_err(|error| halt(&error, Some(line)))?;
        self.check().await?;
        output.say("the container service runs");
        Ok(())
    }

    /// The folder of the config, whose disk has to be there: the service would make the folder on the start disk.
    async fn require_root(&self) -> Result<Option<PathBuf>, Halt> {
        let root = self
            .config
            .as_ref()
            .and_then(|config| config.storage.container_app_root.as_ref());
        let Some(root) = root.map(PathBuf::from) else {
            return Ok(None);
        };
        let looked = self
            .workshop
            .away(move |workshop| require_storage(&*workshop.os, StoragePlace::ContainerAppRoot, &root).map(|()| root));
        let problem = |problem: String| Halt::Failed { problem, command: None };
        let checked = looked.await.map_err(|error| problem(error.reason().to_owned()))?;
        checked.map(Some).map_err(|error| problem(error.to_string()))
    }

    /// Its command can succeed although nothing starts.
    async fn check(&self) -> Result<(), Halt> {
        let config = self.config.as_ref();
        let found = self
            .workshop
            .outside
            .examine_container(config, WantedContainers::Any)
            .await;
        let survey = found.map(|found| ContainerSurvey::new(&container_of(config), Vec::new(), found));
        let problem = survey.and_then(|survey| survey.problem());
        problem.map_or(Ok(()), |problem| Err(Halt::Failed { problem, command: None }))
    }
}

pub(super) fn halt(error: &ToolInstallError, command: Option<String>) -> Halt {
    match error {
        ToolInstallError::Cancelled => Halt::Cancelled,
        error => Halt::Failed {
            problem: error.to_string(),
            command,
        },
    }
}

fn not_made(error: &ImageError) -> Halt {
    if error.is_cancelled() {
        Halt::Cancelled
    } else {
        Halt::Failed {
            problem: error.to_string(),
            command: None,
        }
    }
}
