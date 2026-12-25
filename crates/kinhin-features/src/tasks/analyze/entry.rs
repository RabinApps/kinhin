//! A proposal as the entry of `tasks:` that a person pastes into the config.

use kinhin_config::{SandboxProfile, TaskIsolation, TaskRuntime};

use super::Proposal;
use crate::tasks::describe_seconds;

impl Proposal {
    /// The entry. `run` keeps its lines, so that a quote, a `#` or a `: ` in it means nothing to YAML.
    #[must_use]
    pub fn yaml(&self) -> String {
        let task = &self.task;
        let mut lines = vec!["tasks:".to_owned(), format!("  - name: {}", task.name)];
        if task.run.contains(is_unprintable) {
            // YAML takes such a character only as an escape, which JSON writes in the same way.
            lines.push(format!("    run: {}", serde_json::Value::from(task.run.as_str())));
        } else {
            lines.push("    run: |".to_owned());
            let text = task.run.lines();
            lines.extend(text.map(|line| {
                if line.is_empty() {
                    String::new()
                } else {
                    format!("      {line}")
                }
            }));
        }
        lines.push(format!("    isolation: {}", task.isolation.as_str()));
        lines.extend(
            task.runtime
                .map(|it: TaskRuntime| format!("    runtime: {}", it.as_str())),
        );
        lines.extend(task.image.as_ref().map(|it| format!("    image: {it}")));
        if task.isolation != TaskIsolation::None && task.profile != SandboxProfile::Generic {
            lines.push(format!("    profile: {}", task.profile.as_str()));
        }
        lines.push(format!("    timeout: {}\n", describe_seconds(task.timeout)));
        lines.join("\n")
    }
}

fn is_unprintable(character: char) -> bool {
    character.is_control() && !matches!(character, '\n' | '\r' | '\t')
}
