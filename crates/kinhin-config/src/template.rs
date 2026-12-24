//! The config file a setup starts from. `ConfigTemplate.swift`.

use kinhin_domain::{HostFacts, HostOs, LinuxPlatform, RuntimeId};

/// What `kinhin config init` writes on `host`: a file that loads, with a comment for each key and no account yet.
#[must_use]
pub fn template(host: &HostFacts) -> String {
    let text = if RuntimeId::Tart.is_available(host) {
        include_str!("template/macos.yaml").to_owned()
    } else {
        // Swift only has the text for Linux.
        let (system, location) = match host.os {
            HostOs::Windows => ("Windows", r"%LOCALAPPDATA%\Kinhin\config.yaml"),
            HostOs::Linux | HostOs::MacOs => ("Linux", "~/.local/share/Kinhin/config.yaml"),
        };
        include_str!("template/docker.yaml")
            .replace("{system}", system)
            .replace("{location}", location)
            .replace("{arch}", LinuxPlatform::native(host.arch).runner_label())
    };
    // Git can have checked the files out with the line ends of Windows.
    text.replace('\r', "")
}
