//! How Atlassian's runner is started: what its own `start.sh` runs, without that script. It would put the secret among
//! Java's arguments, which every process of this user can read.

use crate::credential::Credential;
use crate::layout::Layout;

/// Atlassian's own configuration without its log file in the work directory, where a guest's link could have the lines of
/// an earlier step uploaded. The format of a line must stay: the forge reads it.
pub const LOGBACK: &str = r#"<configuration>
  <appender name="STDOUT" class="ch.qos.logback.core.ConsoleAppender">
    <encoder>
      <pattern>[%date{ISO8601}]%replace([%X{buildLogName}]){'\[\]',''} %message%n%rootException</pattern>
    </encoder>
  </appender>
  <root level="INFO"><appender-ref ref="STDOUT" /></root>
  <logger name="com.atlassian.pipelines.runner" level="INFO" />
  <logger name="build" level="INFO" />
  <logger name="build.service.auth-proxy" level="OFF" />
  <logger name="com.netflix" level="OFF" />
  <logger name="com.atlassian.pipelines.stargate" level="OFF" />
  <logger name="com.github.dockerjava" level="OFF" />
</configuration>
"#;

/// The runner itself in the folder where it is installed.
pub const RUNNER: &str = "bin/runner.jar";

/// Java in the folder of the installed runner, on a Linux host.
pub const JAVA: &str = "jdk/bin/java";

/// The JDK in the runner package `program` on a Mac, where it is a bundle.
#[must_use]
pub fn mac_java_home(program: &str) -> String {
    format!("{program}/jdk/Contents/Home")
}

/// The user that the runner's sandbox knows. Not the real name, which is nothing a step has to learn.
pub const USER: &str = "kinhin";

/// The arguments of Java after `java` itself. The secret is not among them: `@…/arguments` is a FIFO.
///
/// The proxy is set as properties, not as `HTTPS_PROXY`: the runner would hand that variable on to each step, where the
/// address means nothing.
#[must_use]
pub fn java_arguments(layout: &Layout, program: &str, credential: &Credential, relay_port: u16) -> Vec<String> {
    let link = layout.link();
    let options = [
        format!("@{link}/control/arguments"),
        "-XX:-UsePerfData".to_owned(),
        "-XX:+DisableAttachMechanism".to_owned(),
        format!("-Djava.io.tmpdir={}", layout.linked_temporary()),
        format!("-Duser.home={link}/home"),
        format!("-Dlogback.configurationFile={link}/logback.xml"),
        "-Dfile.encoding=UTF-8".to_owned(),
        "-Dsun.jnu.encoding=UTF-8".to_owned(),
        // The fleet reads the times in its log.
        "-Duser.timezone=UTC".to_owned(),
    ];
    let proxy = ["http", "https"].into_iter().flat_map(|scheme| {
        [
            format!("-D{scheme}.proxyHost=127.0.0.1"),
            format!("-D{scheme}.proxyPort={relay_port}"),
        ]
    });
    let repository = Some(("repository.uuid", credential.repository.clone()));
    let settings = [
        ("account.uuid", credential.workspace.clone()),
        ("uuid", credential.runner.clone()),
        ("oauth.client.id", credential.client_id.clone()),
        ("directory.working", layout.linked_work()),
        ("environment", "PRODUCTION".to_owned()),
        ("runtime", "macos-tart".to_owned()),
        ("docker.uri", String::new()),
        ("scheduled.state.update.initial.delay.seconds", "0".to_owned()),
        ("scheduled.state.update.period.seconds", "30".to_owned()),
        ("cleanup.previous.folders", "false".to_owned()),
        ("secret.provider.uri", String::new()),
        ("tart.concurrent.runners", "1".to_owned()),
    ];
    let settings = settings
        .into_iter()
        .chain(repository.filter(|(_, repository)| !repository.is_empty()))
        .map(|(name, value)| format!("-Dbitbucket.pipelines.runner.{name}={value}"));
    options
        .into_iter()
        .chain(proxy)
        .chain(settings)
        .chain(["-jar".to_owned(), format!("{program}/{RUNNER}")])
        .collect()
}

/// What the runner's environment holds, by name. Bubblewrap sets it; nothing of ours gets in.
#[must_use]
pub fn environment(layout: &Layout) -> [(&'static str, String); 6] {
    linked_environment(layout, USER, "C.UTF-8", "")
}

/// The variables of a runner that runs as `user`, with `more` folders at the end of its `PATH`.
pub(crate) fn linked_environment(
    layout: &Layout,
    user: &str,
    language: &str,
    more: &str,
) -> [(&'static str, String); 6] {
    let link = layout.link();
    [
        ("HOME", format!("{link}/home")),
        ("LANG", language.to_owned()),
        ("LOGNAME", user.to_owned()),
        ("PATH", format!("{link}/shims:/usr/bin:/bin{more}")),
        ("TMPDIR", layout.linked_temporary()),
        ("USER", user.to_owned()),
    ]
}
