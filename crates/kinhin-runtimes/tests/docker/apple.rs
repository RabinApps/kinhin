//! The Apple container runtime over a scripted `container` command: `AppleContainerRuntimeTests`, `GuestFirewallTests`,
//! `IsolationRuntimeTests` and their siblings in Swift. It is the same fake as for Docker, with other verbs.

mod lifecycle;
mod live;
mod outside;
mod strict;
mod usage;

use std::collections::BTreeMap;
use std::path::Path;
use std::sync::Arc;

use kinhin_domain::{HostOs, InstanceNaming, LinuxPlatform, ShellResult};
use kinhin_runtimes::{AppleContainerRuntime, ApplePool, AppleSettings};
use kinhin_testkit::runtime::conformance::{EXIT_SCRIPT, OUTPUT, OUTPUT_SCRIPT};
use serde_json::json;

use crate::fake::{Call, FakeDocker, State, failure, ok};
use crate::{Bench, services};

const VMINIT: &str = "ghcr.io/apple/containerization/vminit:0.54.0";

/// A Mac with a fake `container`, and the settings of its runtime.
struct Mac {
    bench: Bench,
    settings: AppleSettings,
}

impl Mac {
    fn new() -> Self {
        let mut bench = Bench::new(HostOs::MacOs);
        let tool = Arc::new(FakeDocker::other(simulate));
        bench.docker = tool.clone();
        bench.services = services(tool);
        bench.log = bench.services.log.clone();
        let settings = AppleSettings {
            binary: bench.settings.binary.clone(),
            ..AppleSettings::new(ApplePool::new("img", LinuxPlatform::Arm64))
        };
        Self { bench, settings }
    }

    fn tool(&self) -> &FakeDocker {
        &self.bench.docker
    }

    fn runtime(&self) -> AppleContainerRuntime {
        AppleContainerRuntime::new(
            self.settings.clone(),
            InstanceNaming::default(),
            self.bench.host.clone(),
            self.bench.services.clone(),
        )
    }

    /// The commands that ran, without their arguments that hold a space.
    fn lines(&self) -> Vec<String> {
        let line = |call: &Call| {
            let words = call.arguments.iter().filter(|word| !word.contains(' '));
            words.cloned().collect::<Vec<_>>().join(" ")
        };
        self.tool().calls().iter().map(line).collect()
    }
}

fn digest(digit: char) -> String {
    std::iter::repeat_n(digit, 64).collect()
}

/// Writes what `container image save` does: an OCI layout with the arm64 image and its only layer.
fn save_image(path: &str) {
    let mut archive = tar::Builder::new(std::fs::File::create(path).unwrap());
    let mut add = |name: String, text: &str| {
        let mut header = tar::Header::new_gnu();
        header.set_size(text.len().try_into().unwrap());
        header.set_mode(0o644);
        archive.append_data(&mut header, name, text.as_bytes()).unwrap();
    };
    let manifest = json!({"manifests": [{
        "digest": format!("sha256:{}", digest('a')), "platform": {"architecture": "arm64"},
    }]});
    let layers = json!({"layers": [{"digest": format!("sha256:{}", digest('b'))}]});
    add("index.json".to_owned(), &manifest.to_string());
    add(format!("blobs/sha256/{}", digest('a')), &layers.to_string());
    add(format!("blobs/sha256/{}", digest('b')), "the root file system");
    archive.finish().unwrap();
}

/// What the real command does.
fn simulate(state: &mut State, call: &Call) -> ShellResult {
    let words: Vec<_> = call.arguments.iter().map(String::as_str).collect();
    let listed = |containers: &BTreeMap<String, bool>, all: bool| {
        let names = containers.iter().filter(|(_, runs)| all || **runs);
        ok(&names.map(|(name, _)| name.as_str()).collect::<Vec<_>>().join("\n"))
    };
    let missing = |name: &str| failure(&format!("Error: container not found: {name}"));
    match words.as_slice() {
        ["system", "status"] => ok("apiserver is running\n"),
        ["system", "property", "list", ..] => ok(&json!({"vminit": {"image": VMINIT}}).to_string()),
        ["list", "--quiet"] => listed(&state.containers, false),
        ["list", "--all", "--quiet"] => listed(&state.containers, true),
        ["run", "--detach", "--name", name, ..] => {
            if state.containers.contains_key(*name) {
                return failure(&format!("Error: container already exists: {name}"));
            }
            state.containers.insert((*name).to_owned(), true);
            ok(name)
        }
        ["start", name] => match state.containers.get_mut(*name) {
            Some(runs) => {
                *runs = true;
                ok(name)
            }
            None => missing(name),
        },
        ["delete", "--force", name] => state
            .containers
            .remove(*name)
            .map_or_else(|| missing(name), |_| ok(name)),
        ["image", "list", "--quiet"] => ok(&state.images.join("\n")),
        ["image", "inspect", tag] => {
            if state.images.iter().any(|image| image == tag) {
                ok("[{}]\n")
            } else {
                failure(&format!("Error: image not found: {tag}"))
            }
        }
        ["image", "save", _, "--output", path] => {
            save_image(path);
            ok("")
        }
        ["build", .., "--tag", tag, context] => {
            let layer = std::fs::read_to_string(Path::new(context).join("vminit.tar.gz"));
            assert_eq!(layer.unwrap(), "the root file system");
            state.images.push((*tag).to_owned());
            ok("")
        }
        ["network", "create", "--label", label, name] => {
            let instance = label.split_once('=').unwrap().1;
            state.networks.insert((*name).to_owned(), instance.to_owned());
            ok(name)
        }
        ["network", "list", ..] => {
            let entry = |(name, instance): (&String, &String)| {
                json!({"id": name, "configuration": {
                    "name": name, "labels": {"com.rabinapps.kinhin.instance": instance}, "creationDate": "2026-01-01T00:00:00Z",
                }})
            };
            ok(&json!(state.networks.iter().map(entry).collect::<Vec<_>>()).to_string())
        }
        ["network", "delete", name] => {
            state.networks.remove(*name);
            ok(name)
        }
        ["exec", "-i", name, "/bin/bash", "-ls"] if state.containers.get(*name) == Some(&true) => {
            match call.input.as_deref() {
                Some(OUTPUT_SCRIPT) => ok(OUTPUT),
                Some(EXIT_SCRIPT) => ShellResult {
                    exit_code: 3,
                    ..ShellResult::default()
                },
                _ => ok(""),
            }
        }
        ["exec", _, "/bin/bash", "-c", script] if script.contains("kinhin-firewall-holds") => {
            ok("kinhin-firewall-holds\n")
        }
        _ => failure("Error: container is not running"),
    }
}
