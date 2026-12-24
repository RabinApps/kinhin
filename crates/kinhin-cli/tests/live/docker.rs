//! The Docker of this machine, asked past kinhin, and one that can go away.

use std::fs;
use std::os::unix::fs::PermissionsExt;
use std::path::{Path, PathBuf};
use std::process::Command;

/// Runs a program to its end and returns what it printed.
pub fn run(program: &str, arguments: &[&str]) -> Result<String, String> {
    let output = Command::new(program).args(arguments).output().unwrap();
    if output.status.success() {
        return Ok(String::from_utf8(output.stdout).unwrap());
    }
    let said = [output.stdout, output.stderr].concat();
    Err(format!("{program}: {}", String::from_utf8_lossy(&said)))
}

pub fn docker(arguments: &[&str]) -> String {
    run("docker", arguments).unwrap()
}

/// The containers whose name starts with `prefix`, running or not.
pub fn containers(prefix: &str) -> Vec<String> {
    let filter = format!("name=^{prefix}");
    let names = docker(&["ps", "--all", "--filter", &filter, "--format", "{{.Names}}"]);
    names.lines().map(str::to_owned).collect()
}

/// A `docker` command whose daemon can go away. The containers go on without it, as with Docker's `live-restore`.
pub struct FlakyDocker {
    folder: PathBuf,
}

impl FlakyDocker {
    pub fn new(folder: &Path) -> Self {
        let path = std::env::var("PATH").unwrap();
        let real = std::env::split_paths(&path).map(|folder| folder.join("docker"));
        let real = real.into_iter().find(|file| file.is_file()).unwrap();
        let docker = Self {
            folder: folder.to_owned(),
        };
        let script = format!(
            "#!/bin/bash
if [ -e '{gone}' ]; then
    echo 'Cannot connect to the Docker daemon at unix:///var/run/docker.sock. Is the docker daemon running?' >&2
    exit 1
fi
echo $$ >>'{calls}'
exec '{real}' \"$@\"
",
            gone = docker.gone().display(),
            calls = docker.calls().display(),
            real = real.display(),
        );
        fs::write(docker.program(), script).unwrap();
        fs::set_permissions(docker.program(), fs::Permissions::from_mode(0o755)).unwrap();
        docker
    }

    /// For `KINHIN_DOCKER_PATH`.
    pub fn program(&self) -> PathBuf {
        self.folder.join("docker")
    }

    fn gone(&self) -> PathBuf {
        self.folder.join("docker-is-gone")
    }

    /// The process ids of the commands that were started.
    fn calls(&self) -> PathBuf {
        self.folder.join("docker-calls")
    }

    /// From now on every command fails, and the ones that run lose their connection.
    pub fn go_away(&self) {
        fs::write(self.gone(), "").unwrap();
        for id in fs::read_to_string(self.calls()).unwrap().lines() {
            // Most of them ended long ago, and another program may have the number by now.
            let is_docker = run("ps", &["-o", "comm=", "-p", id]).is_ok_and(|name| name.trim().ends_with("docker"));
            if is_docker {
                let _ = run("kill", &[id]);
            }
        }
    }

    pub fn come_back(&self) {
        fs::remove_file(self.gone()).unwrap();
    }
}
