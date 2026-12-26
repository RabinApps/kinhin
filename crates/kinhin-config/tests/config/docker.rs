//! `docker:`.

use kinhin_config::{ContainerSandbox, Docker};
use kinhin_domain::{DockerPlatform, LinuxPlatform};

use crate::support::{assert_refused, config};

#[test]
fn the_section_is_read_and_has_defaults() {
    let docker = |keys: &str| {
        config(&format!("max_runners: 9\ndocker: {{image: ci{keys}}}"))
            .docker
            .unwrap()
    };
    let minimal = Docker {
        image: "ci".to_owned(),
        base_image: None,
        cpus: 2,
        memory_gb: 4,
        disk_gb: None,
        max_slots: 8,
        min_idle: 0,
        platform: LinuxPlatform::Arm64.into(),
        fleet_labels: true,
        enabled: true,
        provision_script: None,
        toolchains: None,
        runtime_sandbox: None,
    };
    assert_eq!(docker(""), minimal);
    let full = Docker {
        base_image: Some("ubuntu:24.04".to_owned()),
        cpus: 1,
        memory_gb: 1,
        disk_gb: Some(1),
        max_slots: 3,
        min_idle: 3,
        platform: LinuxPlatform::Amd64.into(),
        fleet_labels: false,
        enabled: false,
        provision_script: Some("/setup.sh".to_owned()),
        runtime_sandbox: Some(ContainerSandbox::Gvisor),
        ..minimal
    };
    let keys = ", base_image: 'ubuntu:24.04', cpus: 1, memory_gb: 1, disk_gb: 1, max_slots: 3, min_idle: 3, platform: \
                linux/amd64, fleet_labels: false, enabled: false, provision_script: /setup.sh, runtime_sandbox: gVisor";
    assert_eq!(docker(keys), full);
}

#[test]
fn a_bad_section_is_refused() {
    assert_refused(&[
        (
            "docker: {}",
            "docker.image must not be empty (a Linux OCI image baked with runner agents)",
        ),
        (
            "docker: {image: ''}",
            "docker.image must not be empty (a Linux OCI image baked with runner agents)",
        ),
        (
            "docker: {image: '--privileged'}",
            "docker.image '--privileged' is not a valid image reference (letters, digits and . _ / : @ + -; no \
             leading dash)",
        ),
        (
            "docker: {image: \"img\\n\"}",
            "docker.image 'img\n' is not a valid image reference (letters, digits and . _ / : @ + -; no leading dash)",
        ),
        ("docker: {image: i, cpus: 0}", "docker.cpus must be >= 1"),
        ("docker: {image: i, memory_gb: 0}", "docker.memory_gb must be >= 1"),
        ("docker: {image: i, max_slots: 0}", "docker.max_slots must be >= 1"),
        ("docker: {image: i, min_idle: -1}", "docker.min_idle must be >= 0"),
        ("docker: {image: i, disk_gb: 0}", "docker.disk_gb must be >= 1"),
        (
            "docker: {image: i, base_image: '-x'}",
            "docker.base_image must not start with '-' (an image like ubuntu:24.04 or debian:12)",
        ),
        (
            "docker: {image: i, platform: windows/arm64}",
            "docker.platform must be linux/arm64, linux/amd64 or windows/amd64, got \"windows/arm64\"",
        ),
        (
            "docker: {image: i, provision_script: ''}",
            "docker.provision_script must not be empty (remove the key or point it at a script file)",
        ),
        (
            "docker: {image: i, runtime_sandbox: gvisr}",
            "docker.runtime_sandbox must be one of gvisor, got 'gvisr' — did you mean 'gvisor'?",
        ),
        (
            "docker: {image: i, runtime_sandbox: kata}",
            "docker.runtime_sandbox must be one of gvisor, got 'kata'",
        ),
        (
            "docker: {image: i, toolchains: {specs: [dotnet@8]}}",
            "docker.toolchains: toolchains.specs: 'dotnet@8' names a version that dotnet's Linux installer ignores; \
             write 'dotnet'",
        ),
    ]);
}

#[test]
fn an_image_of_microsoft_is_used_as_it_is() {
    for (image, platform, is_ours) in [
        ("mcr.microsoft.com/windows/servercore:ltsc2022", "windows/amd64", false),
        ("ci", "windows/amd64", true),
        ("mcr.microsoft.com/dotnet/sdk:9.0", "linux/amd64", true),
    ] {
        let docker = config(&format!("docker: {{image: '{image}', platform: {platform}}}"));
        assert_eq!(docker.docker.unwrap().is_image_ours(), is_ours, "{image} {platform}");
    }
}

#[test]
fn windows_containers_have_no_setting_of_linux_ones() {
    let windows = |more: &str| format!("docker: {{image: i, platform: windows/amd64{more}}}");
    let of_an_image = ", cpus: 4, base_image: 'my/windows:1', provision_script: /setup.ps1";
    let docker = config(&windows(of_an_image)).docker.unwrap();
    assert_eq!((docker.platform, docker.cpus), (DockerPlatform::WindowsAmd64, 4));
    assert_eq!(docker.base_image.as_deref(), Some("my/windows:1"));
    assert_eq!(docker.provision_script.as_deref(), Some("/setup.ps1"));
    for (key, value, instead) in [
        (
            "toolchains",
            "{specs: [node@22]}",
            " (install what jobs need with docker.provision_script, a PowerShell script)",
        ),
        ("runtime_sandbox", "gvisor", ""),
    ] {
        let message = format!("docker.{key} is for Linux containers, and docker.platform is windows/amd64{instead}");
        assert_refused(&[(&*windows(&format!(", {key}: {value}")), &*message)]);
    }
}
