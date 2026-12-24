//! What the user should know before adding a task. `TaskAnalysis.Warning`

use kinhin_domain::HostOs;
use serde::Serialize;

/// Something that the analysis of a file or folder cannot settle by itself.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase", rename_all_fields = "camelCase")]
pub enum ProposalWarning {
    /// No file of the folder says how to build or test it.
    NoCommandInFolder {},
    /// The folder asks for tools that kinhin cannot install.
    UnmatchedTools {
        /// Those tools.
        #[serde(rename = "_0")]
        names: Vec<String>,
    },
    /// The folder cannot be cloned.
    NoRemoteFolder {},
    /// The script calls nothing that kinhin knows.
    NoLanguageOrToolInFile {},
    /// The script is for something else than a shell, which is what runs a task.
    NotAShellScript {
        /// Its language.
        language: String,
    },
    /// Nobody knows what the images have.
    ConfigUnreadable {},
    /// The task needs an image with Xcode.
    NeedsFullXcode {
        /// Such an image.
        image: String,
    },
    /// The task reads variables that nobody sets for it.
    EnvironmentVariables {
        /// The variables, as the script writes them.
        #[serde(rename = "_0")]
        names: Vec<String>,
    },
    /// The folder needs Xcode, which no toolchain brings.
    FullXcodeNeeded {
        /// An image that has it.
        image: String,
        /// The version that the folder asks for.
        #[serde(skip_serializing_if = "Option::is_none")]
        pinned_version: Option<String>,
    },
}

impl ProposalWarning {
    /// In English, for a host with `host`.
    #[must_use]
    pub fn describe(&self, host: HostOs) -> String {
        let noun = host.noun();
        let (runner, is_mac) = match host {
            HostOs::MacOs => ("runner VM", true),
            HostOs::Linux | HostOs::Windows => ("Docker container", false),
        };
        match self {
            Self::NoCommandInFolder {} => {
                "No build or test command was found in the folder; edit run before adding the task.".to_owned()
            }
            Self::UnmatchedTools { names } => {
                format!("Not in the catalog, so no task can install them: {}", listed(names))
            }
            Self::NoRemoteFolder {} => format!(
                "A {runner} cannot see a folder on this {noun}, so this task runs here with no isolation. Give the \
                 folder a git remote to run it in a {runner}."
            ),
            Self::NoLanguageOrToolInFile {} => {
                "No language or tool was detected in the file; edit run before adding the task.".to_owned()
            }
            Self::NotAShellScript { language } => format!(
                "The file is {language}, but a task is read by a shell; edit run so that it calls the program for \
                 {language}."
            ),
            Self::ConfigUnreadable {} => {
                "kinhin could not read config.yaml, so it does not know what the image bakes. \
                                          The check shows which tools are missing."
                    .to_owned()
            }
            Self::NeedsFullXcode { .. } | Self::FullXcodeNeeded { .. } if !is_mac => {
                format!("This needs Xcode, which runs only on a Mac, so the task cannot work on this {noun}.")
            }
            Self::NeedsFullXcode { image } => {
                format!("This needs full Xcode: prepare the image from a base that includes it, such as {image}.")
            }
            Self::EnvironmentVariables { names } => format!(
                "The run references environment variables ({}). A {runner} does not inherit this {noun}'s environment: \
                 put non-sensitive values in env: and secrets in secrets:, read as $KINHIN_SECRETS_DIR/NAME or, with \
                 env: true, as $NAME.",
                names.join(", ")
            ),
            Self::FullXcodeNeeded { image, pinned_version } => {
                let pin = pinned_version
                    .as_ref()
                    .map(|version| format!(" (pins Xcode {version})"));
                format!(
                    "Full Xcode is needed{} and cannot be installed as a toolchain: set base_image: (or `image prepare \
                     --source`) to an image that includes it, such as {image}",
                    pin.unwrap_or_default()
                )
            }
        }
    }
}

/// `a, b, and c`.
fn listed(names: &[String]) -> String {
    match names {
        [first, second] => format!("{first} and {second}"),
        [first @ .., last] if !first.is_empty() => format!("{}, and {last}", first.join(", ")),
        _ => names.concat(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn texts(names: &[&str]) -> Vec<String> {
        names.iter().map(|name| (*name).to_owned()).collect()
    }

    #[test]
    fn a_warning_speaks_of_this_host() {
        let image = || "an-image".to_owned();
        let warnings = [
            ProposalWarning::NoRemoteFolder {},
            ProposalWarning::EnvironmentVariables {
                names: texts(&["$A", "$B"]),
            },
            ProposalWarning::NeedsFullXcode { image: image() },
            ProposalWarning::FullXcodeNeeded {
                image: image(),
                pinned_version: None,
            },
        ];
        for warning in &warnings {
            let [mac, linux, pc] = [HostOs::MacOs, HostOs::Linux, HostOs::Windows].map(|os| warning.describe(os));
            assert!(mac.contains("runner VM") || mac.contains("such as an-image"), "{mac}");
            assert!(linux.contains("this Linux host") && !linux.contains("VM"), "{linux}");
            assert!(pc.contains("this Windows PC"), "{pc}");
        }
        let pinned = ProposalWarning::FullXcodeNeeded {
            image: image(),
            pinned_version: Some("26.1".to_owned()),
        };
        let text = pinned.describe(HostOs::MacOs);
        assert!(
            text.starts_with("Full Xcode is needed (pins Xcode 26.1) and cannot"),
            "{text}"
        );
    }

    #[test]
    fn names_are_listed_as_a_person_does() {
        let lists = [&[][..], &["a"], &["a", "b"], &["a", "b", "c"]].map(|names| listed(&texts(names)));
        assert_eq!(lists, ["", "a", "a and b", "a, b, and c"]);
    }

    #[test]
    fn it_is_written_as_swift_did() {
        let warnings = [
            ProposalWarning::NoRemoteFolder {},
            ProposalWarning::UnmatchedTools { names: texts(&["x"]) },
            ProposalWarning::FullXcodeNeeded {
                image: "i".to_owned(),
                pinned_version: Some("26".to_owned()),
            },
        ];
        let expected = r#"[{"noRemoteFolder":{}},{"unmatchedTools":{"_0":["x"]}},{"fullXcodeNeeded":{"image":"i","pinnedVersion":"26"}}]"#;
        assert_eq!(serde_json::to_string(&warnings).unwrap(), expected);
    }
}
