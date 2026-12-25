//! The text of the task for the Task Scheduler of Windows.

use super::escaped;
use super::scheduler::OwnTask;

/// The task that runs `launcher` with the path `settings` when its user logs on. It needs no administrator, because the
/// trigger and the rights are those of this user alone.
///
/// The launcher starts a daemon that failed again. `RestartOnFailure` is for a launcher that Windows could not start. The
/// priority is that of a program the user starts: the usual one of a task slows down the jobs too.
fn text(task: &OwnTask, launcher: &str, settings: &str) -> String {
    let (user, launcher, settings) = (escaped(&task.user), escaped(launcher), escaped(settings));
    format!(
        r#"<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo>
    <Description>kinhin CI runner fleet</Description>
  </RegistrationInfo>
  <Triggers>
    <LogonTrigger>
      <Enabled>true</Enabled>
      <UserId>{user}</UserId>
    </LogonTrigger>
  </Triggers>
  <Principals>
    <Principal id="Author">
      <UserId>{user}</UserId>
      <LogonType>InteractiveToken</LogonType>
      <RunLevel>LeastPrivilege</RunLevel>
    </Principal>
  </Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <StartWhenAvailable>true</StartWhenAvailable>
    <IdleSettings>
      <StopOnIdleEnd>false</StopOnIdleEnd>
      <RestartOnIdle>false</RestartOnIdle>
    </IdleSettings>
    <ExecutionTimeLimit>PT0S</ExecutionTimeLimit>
    <Priority>5</Priority>
    <RestartOnFailure>
      <Interval>PT1M</Interval>
      <Count>255</Count>
    </RestartOnFailure>
  </Settings>
  <Actions Context="Author">
    <Exec>
      <Command>{launcher}</Command>
      <Arguments>"{settings}"</Arguments>
    </Exec>
  </Actions>
</Task>
"#
    )
}

/// The bytes of the file for `schtasks`, which only reads every letter right when they are UTF-16 with a mark in front.
pub(super) fn file(task: &OwnTask, launcher: &str, settings: &str) -> Vec<u8> {
    let text = text(task, launcher, settings);
    let units = [0xFEFF].into_iter().chain(text.encode_utf16());
    units.flat_map(u16::to_le_bytes).collect()
}
