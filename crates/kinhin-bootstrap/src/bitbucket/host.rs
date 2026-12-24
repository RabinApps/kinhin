//! The runner on the machine itself. `HostRuntime+Bitbucket.swift`.
//!
//! The forge made the runner already. Its own `start.sh` takes the OAuth secret as an argument, which every user of the
//! machine can read. So Java starts here without that script, with the settings that Swift gives a runner outside its
//! guest (`OutsideRunnerProgram`), and reads the secret from its standard input: it is in no argument, in no variable
//! that a job inherits, and on no disk.
//!
//! The runner knows no single job. It stays until the fleet replaces its instance, and then deletes it on the server.

use std::collections::BTreeMap;
use std::path::Path;

use kinhin_domain::{HostOs, IsolationMode, RegistrationRequest};

use super::{Runner, runners};
use crate::BootstrapError;
use crate::host::{HostAgent, HostCommand, HostFile, HostRegistration, HostRunner};

const WORK: &str = "work";
const LOG_SETTINGS: &str = "logback.xml";
/// Atlassian's own, without its second log in the folder of the jobs. The form of the lines has to stay: the fleet reads
/// in them whether the runner had a job.
const LOGBACK: &str = include_str!("../scripts/bitbucket/logback.xml");

/// `agents` is the folder with the runner agents.
pub(crate) fn host_registration(
    request: &RegistrationRequest<'_>,
    folder: &Path,
    agents: &Path,
    os: HostOs,
) -> Result<HostRegistration, BootstrapError> {
    // A job here can read the secret in the memory of its runner, and it is good for every later job.
    if request.route.isolation.mode == IsolationMode::Strict {
        return Err(BootstrapError::StrictBitbucket);
    }
    let runtime = match os {
        HostOs::MacOs => "macos",
        HostOs::Linux => "linux-shell",
        HostOs::Windows => return Err(BootstrapError::UncheckedBitbucketRunner),
    };
    let program = agents.join("bitbucket-runner").join("bin").join("runner.jar");
    let places = Places {
        folder: text(folder)?,
        program: text(&program)?,
        runtime,
    };
    let runners = runners(request)?;
    let runners = (1..)
        .zip(&runners)
        .map(|(index, runner)| places.runner(index, runner, os));
    Ok(HostRegistration {
        agent: HostAgent::Bitbucket,
        runners: runners.collect::<Result<_, _>>()?,
    })
}

fn text(path: &Path) -> Result<&str, BootstrapError> {
    path.to_str()
        .ok_or_else(|| BootstrapError::UnreadablePath(path.to_path_buf()))
}

struct Places<'a> {
    /// The one of the instance.
    folder: &'a str,
    program: &'a str,
    /// What Atlassian calls this system.
    runtime: &'a str,
}

impl Places<'_> {
    fn runner(&self, index: usize, runner: &Runner<'_>, os: HostOs) -> Result<HostRunner, BootstrapError> {
        let bundle: Vec<_> = runner.bundle.expose().split('|').collect();
        let [workspace, repository, uuid, client, secret] = *bundle else {
            return Err(BootstrapError::MissingBitbucketBundle(runner.name.clone()));
        };
        let own = format!("bitbucket-{index}");
        let folder = Path::new(self.folder).join(&own);
        let place = |name: &str| folder.join(name).to_string_lossy().into_owned();
        let work = place(WORK);
        let settings = [
            ("account.uuid", workspace),
            ("repository.uuid", repository),
            ("uuid", uuid),
            ("oauth.client.id", client),
            ("directory.working", &work),
            ("environment", "PRODUCTION"),
            ("runtime", self.runtime),
            ("docker.uri", ""),
            ("scheduled.state.update.initial.delay.seconds", "0"),
            ("scheduled.state.update.period.seconds", "30"),
            ("cleanup.previous.folders", "false"),
            ("secret.provider.uri", ""),
            ("tart.concurrent.runners", "1"),
        ];
        // A runner of the whole workspace has no repository.
        let settings = settings
            .into_iter()
            .filter(|(name, value)| *name != "repository.uuid" || !value.is_empty());
        let mut arguments = vec![
            "@/dev/stdin".to_owned(),
            "-XX:-UsePerfData".to_owned(),
            "-XX:+DisableAttachMechanism".to_owned(),
            "-Dfile.encoding=UTF-8".to_owned(),
            "-Dsun.jnu.encoding=UTF-8".to_owned(),
            // The times in its log are then the same everywhere.
            "-Duser.timezone=UTC".to_owned(),
            format!("-Dlogback.configurationFile={}", place(LOG_SETTINGS)),
        ];
        arguments.extend(settings.map(|(name, value)| setting(name, value)));
        arguments.extend(["-jar".to_owned(), self.program.to_owned()]);
        Ok(HostRunner {
            folder: own,
            folders: vec![WORK.to_owned()],
            config: Some(HostFile {
                name: LOG_SETTINGS.to_owned(),
                content: LOGBACK.to_owned(),
            }),
            token: None,
            register: None,
            refusal: None,
            run: HostCommand {
                program: HostAgent::Bitbucket.program(os).to_owned(),
                arguments,
                environment: BTreeMap::new(),
            },
            input: Some(argument_file(&setting("oauth.client.secret", secret))),
            settles: true,
            removal: None,
        })
    }
}

fn setting(name: &str, value: &str) -> String {
    format!("-Dbitbucket.pipelines.runner.{name}={value}")
}

/// `argument` as the only one in an argument file of Java.
fn argument_file(argument: &str) -> String {
    format!("\"{}\"\n", argument.replace('\\', r"\\").replace('"', "\\\""))
}
