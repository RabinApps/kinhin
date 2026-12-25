//! The keys about the whole fleet, `vm:`, `reserve:` and the caches.

use kinhin_config::{Eta, Fleet, Guest, Placement, Reserve, Storage, Tart, TartCache, ToolchainCache, Vm};

use crate::support::{assert_loads, assert_refused, config};

// Swift: ConfigTests.testDefaults, AccountsConfigTests.testEmptyAccountsIsTheTemplateState.
#[test]
fn what_is_left_out_has_a_default() {
    let config = config("labels: [mac]");
    let fleet = Fleet {
        labels: vec!["mac".to_owned()],
        min_runners: 0,
        max_runners: 2,
        warm_pool: 0,
        warm_max_age_minutes: 60,
        runners_per_vm: 1,
        isolation: None,
        poll_interval: 20,
        auto_resume: false,
        autostart: true,
        token_ttl: 3000,
    };
    assert_eq!(config.fleet, fleet);
    let vm = Vm {
        cpu: 4,
        memory_gb: 8,
        ephemeral: true,
        disk_gb: None,
    };
    assert_eq!(config.vm, vm);
    let guest = Guest {
        boot_timeout: 300,
        disk_gb: None,
        tart_path: None,
        softnet: false,
        runner_user_sudo: false,
        runner_sandbox: false,
        image_bake_timeout: None,
        tart: Tart::default(),
    };
    assert_eq!(config.guest, guest);
    let toolchain_cache = ToolchainCache {
        auto_prune: true,
        max_age_days: 30,
        max_gb: 50,
    };
    assert_eq!(config.toolchain_cache, toolchain_cache);
    assert_eq!(config.tart_cache, TartCache::default());
    assert!(!config.tart_cache.is_bounded());
    assert_eq!(config.max_project_images, 8);
    assert_eq!(config.reserve, Reserve::default());
    assert_eq!(config.placement, Placement::default());
    assert_eq!(config.eta, Eta::default());
    assert_eq!(config.storage, Storage::default());
    assert!(config.tart_enabled && config.tasks.is_empty() && config.projects.is_empty());
    assert!(config.container.is_none() && config.docker.is_none() && config.runtimes.is_none());
}

#[test]
fn the_fleets_keys_are_read() {
    let config = config(
        "min_runners: 1\nmax_runners: 8\nwarm_pool: 2\nwarm_max_age_minutes: 5\nrunners_per_vm: 8\nisolation: Shared\n\
         poll_interval: 5\nauto_resume: yes\nautostart: off\ntoken_ttl: 3600\nmax_project_images: 1\nreserve: {cpu: 2, \
         memory_gb: 4}\ntoolchain_cache: {auto_prune: no, max_age_days: 1, max_gb: 0}\ntart_cache: {max_age_days: 7, max_gb: 100}",
    );
    let fleet = Fleet {
        labels: ["self-hosted", "macos", "arm64"].map(str::to_owned).to_vec(),
        min_runners: 1,
        max_runners: 8,
        warm_pool: 2,
        warm_max_age_minutes: 5,
        runners_per_vm: 8,
        isolation: Some(kinhin_domain::IsolationMode::Shared),
        poll_interval: 5,
        auto_resume: true,
        autostart: false,
        token_ttl: 3600,
    };
    assert_eq!(config.fleet, fleet);
    assert_eq!(config.max_project_images, 1);
    assert_eq!((config.reserve.cpu, config.reserve.memory_gb), (2, 4));
    let cache = config.toolchain_cache;
    assert_eq!((cache.auto_prune, cache.max_age_days, cache.max_gb), (false, 1, 0));
    assert_eq!((config.tart_cache.max_age_days, config.tart_cache.max_gb), (7, 100));
    for (max_gb, max_age_days, expected) in [(0, 7, true), (100, 0, true), (0, 0, false)] {
        let cache = TartCache { max_gb, max_age_days };
        assert_eq!(cache.is_bounded(), expected, "{cache:?}");
    }
}

// Swift: ConfigTests' and ConfigValidationMessagesTests' limits.
#[test]
fn the_fleets_limits_are_checked() {
    assert_refused(&[
        ("labels: []", "labels must not be empty"),
        ("min_runners: -1", "min_runners must be >= 0"),
        ("max_runners: 0", "max_runners must be >= 1"),
        (
            "min_runners: 3\nmax_runners: 2",
            "max_runners (2) must be >= min_runners (3)",
        ),
        ("warm_pool: -1", "warm_pool must be >= 0"),
        ("warm_pool: 3", "warm_pool (3) must be <= max_runners (2)"),
        ("warm_max_age_minutes: 4", "warm_max_age_minutes must be >= 5"),
        ("runners_per_vm: 0", "runners_per_vm must be >= 1"),
        (
            "runners_per_vm: 9",
            "runners_per_vm must be <= 8 (each runner shares the VM's CPU and RAM)",
        ),
        (
            "poll_interval: 4",
            "poll_interval must be >= 5 seconds (polling faster risks hitting the forge API rate limits)",
        ),
        (
            "isolation: paranoid",
            "isolation must be one of strict, shared, none, got 'paranoid'",
        ),
        (
            "isolation: strct",
            "isolation must be one of strict, shared, none, got 'strct' — did you mean 'strict'?",
        ),
        (
            "token_ttl: 59",
            "token_ttl must be between 60 and 3600 seconds (registration tokens expire after one hour), got 59",
        ),
        (
            "token_ttl: 3601",
            "token_ttl must be between 60 and 3600 seconds (registration tokens expire after one hour), got 3601",
        ),
        ("max_project_images: 0", "max_project_images must be >= 1"),
        ("reserve: {cpu: -1}", "reserve.cpu must be >= 0"),
        ("reserve: {memory_gb: -1}", "reserve.memory_gb must be >= 0"),
        ("reserve: {disk_gb: -1}", "reserve.disk_gb must be >= 0"),
        (
            "toolchain_cache: {max_age_days: -1}",
            "toolchain_cache.max_age_days must be >= 0 (0 = no age limit)",
        ),
        (
            "toolchain_cache: {auto_prune: false}",
            "toolchain_cache: set auto_prune: false together with explicit max_age_days / max_gb values, or remove \
             the section (the defaults are auto_prune: true, 30 days, 50 GB)",
        ),
        (
            "toolchain_cache: {max_gb: -1}",
            "toolchain_cache.max_gb must be >= 0 (0 = no size limit)",
        ),
        (
            "tart_cache: {max_age_days: -1}",
            "tart_cache.max_age_days must be >= 0 (0 = no age limit)",
        ),
        (
            "tart_cache: {max_gb: -1}",
            "tart_cache.max_gb must be >= 0 (0 = no size limit)",
        ),
    ]);
}

// Swift: VMDiskConfigTests, ConfigTests.
#[test]
fn a_vm_and_what_its_users_may_do() {
    let config = config(
        "vm: {cpu: 1, memory_gb: 2, ephemeral: no, disk_gb: 80}\nvm_boot_timeout: 30\ntart_path: /opt/tart\n\
         tart_softnet: true\nrunner_user_sudo: true\nrunner_sandbox: true\nimage_bake_timeout: 45m\n\
         tart: {macos: {provision_script: /mac.sh}, linux: {provision_script: /linux.sh}}",
    );
    let vm = Vm {
        cpu: 1,
        memory_gb: 2,
        ephemeral: false,
        disk_gb: Some(80),
    };
    assert_eq!(config.vm, vm);
    let guest = Guest {
        boot_timeout: 30,
        disk_gb: Some(80),
        tart_path: Some("/opt/tart".to_owned()),
        softnet: true,
        runner_user_sudo: true,
        runner_sandbox: true,
        image_bake_timeout: Some(2_700),
        tart: Tart {
            macos_provision_script: Some("/mac.sh".to_owned()),
            linux_provision_script: Some("/linux.sh".to_owned()),
        },
    };
    assert_eq!(config.guest, guest);
    assert_refused(&[
        ("vm: {cpu: 0}", "vm.cpu must be >= 1"),
        ("vm: {memory_gb: 1}", "vm.memory_gb must be >= 2"),
        ("vm: {disk_gb: 0}", "vm.disk_gb must be >= 1"),
        (
            "vm_boot_timeout: 29",
            "vm_boot_timeout must be between 30 and 3600 seconds, got 29",
        ),
        (
            "vm_boot_timeout: 3601",
            "vm_boot_timeout must be between 30 and 3600 seconds, got 3601",
        ),
        ("disk_gb: -1", "disk_gb must be >= 0"),
        (
            "tart: {macos: {provision_script: ''}}",
            "tart.macos.provision_script must not be empty (remove the key or point it at a script file)",
        ),
        (
            "tart: {linux: {provision_script: ''}}",
            "tart.linux.provision_script must not be empty (remove the key or point it at a script file)",
        ),
    ]);
}

// Swift: ConfigValidationMessagesTests.testImageBakeTimeoutIsAnOptionalDurationWithARange.
#[test]
fn the_bake_timeout_is_a_duration_from_a_minute_to_a_day() {
    for (raw, seconds) in [("60", 60), ("45m", 2_700), ("1d", 86_400)] {
        let guest = config(&format!("image_bake_timeout: {raw}")).guest;
        assert_eq!(guest.image_bake_timeout, Some(seconds), "{raw}");
    }
    for raw in ["0", "59s", "25h", "-5", "soon", ""] {
        let text = format!("image_bake_timeout: '{raw}'");
        let message = format!("image_bake_timeout must be a duration from 1m to 1d, such as 45m or 2h, got \"{raw}\"");
        assert_refused(&[(text.as_str(), message.as_str())]);
    }
}

#[test]
fn the_planned_disk_goes_before_the_vms_own() {
    assert_eq!(config("disk_gb: 40\nvm: {disk_gb: 80}").guest.disk_gb, Some(40));
    assert_eq!(config("disk_gb: 0").guest.disk_gb, Some(0));
}

// Swift: IsolationConfigTests.testAFleetWideStrictForcesSoftnetAndKeepsTheRunners.
#[test]
fn a_strict_fleet_always_has_softnet() {
    let strict = config("isolation: strict\nrunners_per_vm: 3\ntart_softnet: false");
    assert!(strict.guest.softnet);
    assert_eq!(strict.fleet.runners_per_vm, 3);
    assert!(!config("isolation: shared\nrunners_per_vm: 3").guest.softnet);
}

#[test]
fn an_empty_section_is_as_good_as_none() {
    assert_loads(&[
        "vm: {}\nreserve: {}\ntoolchain_cache: {}\ntart_cache: {}\nruntimes: {}",
        "vm:\nlabels:\n",
    ]);
}
