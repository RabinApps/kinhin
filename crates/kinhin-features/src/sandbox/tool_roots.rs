//! The folders that a program needs to be read from. `SandboxReadRules.toolRoots`.

use kinhin_config::ReadRules;

/// The folders with each of `programs` and with what was installed beside it, to be read inside a closed one. Never a home
/// folder or one above it.
#[must_use]
pub fn tool_roots(programs: &[String], rules: &ReadRules<'_>) -> Vec<String> {
    let mut roots = Vec::new();
    for program in programs {
        for path in [program.clone(), rules.probe.resolve_links(program)] {
            let folder = parent(&path);
            // Homebrew links libraries from everywhere below its folder.
            if let Some((homebrew, _)) = path.split_once("/Cellar/") {
                roots.push(homebrew.to_owned());
            } else if folder.ends_with("/bin") {
                let prefix = parent(folder);
                roots.push(folder.to_owned());
                roots.extend(["lib", "libexec", "include"].map(|name| format!("{prefix}/{name}")));
            } else {
                roots.push(folder.to_owned());
            }
        }
    }
    let mut kept: Vec<String> = Vec::new();
    for root in roots {
        if !rules.holds_home(&root) && !kept.contains(&root) {
            kept.push(root);
        }
    }
    kept
}

fn parent(path: &str) -> &str {
    path.rsplit_once(['/', '\\']).map_or("", |(parent, _)| parent)
}
