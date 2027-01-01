//! The keys `config.yaml` may have, section by section, so that a typo such as `max_runner:` is reported instead of
//! ignored.

use crate::suggestion;
use crate::yaml::Node;

/// The keys of one mapping, in the order they are suggested in.
#[derive(Debug)]
struct Schema(&'static [(&'static str, Child)]);

/// What a key holds.
#[derive(Debug)]
enum Child {
    /// A value, or a mapping that the loader checks itself.
    Value,
    /// A mapping with known keys.
    Object(Schema),
    /// A list of them.
    List(Schema),
    /// Names the user picks, each with a mapping with known keys.
    Map(Schema),
}

use Child::{List, Map, Object, Value};

/// Top-level keys that start with this are the user's own, for notes and YAML anchors.
const USER_PREFIX: &str = "x-";

const TOOLCHAINS: Child = Object(Schema(&[
    ("specs", Value),
    ("brew", Value),
    ("stacks", Value),
    (
        "releases",
        Map(Schema(&[
            ("checksum", Value),
            ("repository", Value),
            ("base_url", Value),
        ])),
    ),
    ("cache", Value),
]));

const DOCKER_SETTING: Child = Object(Schema(&[
    ("cache", Value),
    ("build_cache", Value),
    ("build_cache_gb", Value),
]));

const WEBHOOK: Schema = Schema(&[
    ("name", Value),
    ("url", Value),
    ("format", Value),
    ("events", Value),
    ("headers_keychain", Value),
    ("min_severity", Value),
    ("notify_on_resolve", Value),
]);

const POOL: Schema = Schema(&[
    ("enabled", Value),
    ("image", Value),
    ("cpus", Value),
    ("memory_gb", Value),
    ("labels", Value),
    ("base_image", Value),
    ("fleet_labels", Value),
    ("min_idle", Value),
    ("disk_gb", Value),
    ("docker", DOCKER_SETTING),
    ("flags", Value),
    ("max", Value),
    ("platform", Value),
    ("default", Value),
    ("provision_script", Value),
    ("toolchains", TOOLCHAINS),
]);

const CONTAINER: Schema = Schema(&[
    ("enabled", Value),
    ("image", Value),
    ("cpus", Value),
    ("memory_gb", Value),
    ("labels", Value),
    ("base_image", Value),
    ("fleet_labels", Value),
    ("min_idle", Value),
    ("disk_gb", Value),
    ("docker", DOCKER_SETTING),
    ("flags", Value),
    ("platform", Value),
    ("pools", Map(POOL)),
    ("registry_cache_ttl_hours", Value),
    ("provision_script", Value),
    ("toolchains", TOOLCHAINS),
]);

const DOCKER: Schema = Schema(&[
    ("enabled", Value),
    ("image", Value),
    ("cpus", Value),
    ("memory_gb", Value),
    ("max_slots", Value),
    ("base_image", Value),
    ("platform", Value),
    ("fleet_labels", Value),
    ("min_idle", Value),
    ("disk_gb", Value),
    ("provision_script", Value),
    ("toolchains", TOOLCHAINS),
    ("runtime_sandbox", Value),
]);

const HYPERV: Schema = Schema(&[
    ("enabled", Value),
    ("image", Value),
    ("user", Value),
    ("switch", Value),
    ("cpus", Value),
    ("memory_gb", Value),
    ("max_slots", Value),
    ("fleet_labels", Value),
    ("min_idle", Value),
]);

const RUNTIMES: Schema = Schema(&[
    ("default", Value),
    ("budget", Value),
    (
        "routes",
        List(Schema(&[
            ("pattern", Value),
            ("runtime", Value),
            ("consent", Value),
            ("isolation", Value),
        ])),
    ),
    ("tart", Object(Schema(&[("enabled", Value)]))),
    ("borrow_idle", Value),
]);

const IMAGE: Schema = Schema(&[
    ("name", Value),
    ("labels", Value),
    ("update", Value),
    ("toolchains", TOOLCHAINS),
    ("base_image", Value),
    ("warm_pool", Value),
    ("min_idle", Value),
    ("provision_script", Value),
]);

const TART_GUEST: Schema = Schema(&[("provision_script", Value)]);

const PROJECT: Schema = Schema(&[
    ("pattern", Value),
    ("repo_file", Value),
    ("toolchains", TOOLCHAINS),
    ("share_cache", Value),
    ("isolation", Value),
]);

const ACCOUNT: Schema = Schema(&[
    ("name", Value),
    ("forge", Value),
    ("scope", Value),
    ("instance", Value),
    ("labels", Value),
    ("isolation", Value),
    ("allow_insecure_http", Value),
    ("scale_set", Object(Schema(&[("name", Value), ("runner_group", Value)]))),
]);

const HEALING: Schema = Schema(&[
    ("enabled", Value),
    ("auto", Value),
    ("ai", Value),
    (
        "ollama",
        Object(Schema(&[
            ("host", Value),
            ("model", Value),
            ("fast_model", Value),
            ("keep_alive", Value),
        ])),
    ),
    ("max_attempts", Value),
    ("idle_reclaim", Value),
    ("idle_grace", Value),
]);

const TELEMETRY: Schema = Schema(&[
    ("enabled", Value),
    ("endpoint", Value),
    ("signals", Value),
    ("persist", Value),
    ("protocol", Value),
    ("export_interval_seconds", Value),
    ("export_interval", Value),
    ("job_attributes", Value),
    ("resource_attributes", Value),
    ("prometheus_listen", Value),
    ("log_format", Value),
    ("sampling_ratio", Value),
    ("log_level", Value),
    ("headers_keychain", Value),
    ("ca_file", Value),
]);

const ALERTS: Schema = Schema(&[
    ("enabled", Value),
    ("webhook", Object(WEBHOOK)),
    ("webhooks", List(WEBHOOK)),
    ("min_severity", Value),
    ("cooldown_seconds", Value),
    ("notify_on_resolve", Value),
]);

const TASK: Schema = Schema(&[
    ("name", Value),
    ("run", Value),
    (
        "schedule",
        Object(Schema(&[("cron", Value), ("timezone", Value), ("every", Value)])),
    ),
    ("runtime", Value),
    ("image", Value),
    ("isolation", Value),
    ("profile", Value),
    ("timeout", Value),
    ("retries", Value),
    ("concurrency", Value),
    ("missed", Value),
    ("env", Value),
    ("secrets", Value),
    ("network", Value),
    ("artifacts", Value),
    ("notify", Value),
    ("allow_read", Value),
    ("inspect_tls", Value),
]);

const PLACEMENT: Schema = Schema(&[
    ("enabled", Value),
    (
        "sizes",
        Map(Schema(&[("cpus", Value), ("memory_gb", Value), ("disk_gb", Value)])),
    ),
    ("exclude", Value),
]);

static ROOT: Schema = Schema(&[
    ("version", Value),
    ("repo", Value),
    ("labels", Value),
    ("min_runners", Value),
    ("max_runners", Value),
    ("warm_pool", Value),
    ("warm_max_age_minutes", Value),
    ("runners_per_vm", Value),
    ("isolation", Value),
    ("strict_runners_per_vm", Value),
    ("poll_interval", Value),
    ("auto_resume", Value),
    ("autostart", Value),
    ("token_ttl", Value),
    (
        "vm",
        Object(Schema(&[
            ("cpu", Value),
            ("memory_gb", Value),
            ("ephemeral", Value),
            ("disk_gb", Value),
        ])),
    ),
    ("image", Value),
    ("images", List(IMAGE)),
    ("image_labels", Value),
    ("image_min_idle", Value),
    ("base_image", Value),
    ("vm_boot_timeout", Value),
    ("image_bake_timeout", Value),
    ("disk_gb", Value),
    ("tart_path", Value),
    ("tart_softnet", Value),
    ("runner_user_sudo", Value),
    ("runner_sandbox", Value),
    (
        "reserve",
        Object(Schema(&[("cpu", Value), ("memory_gb", Value), ("disk_gb", Value)])),
    ),
    ("gitea", Value),
    ("forgejo", Value),
    ("container", Object(CONTAINER)),
    ("docker", Object(DOCKER)),
    ("hyperv", Object(HYPERV)),
    ("runtimes", Object(RUNTIMES)),
    ("provision_script", Value),
    (
        "tart",
        Object(Schema(&[("macos", Object(TART_GUEST)), ("linux", Object(TART_GUEST))])),
    ),
    ("toolchains", TOOLCHAINS),
    (
        "toolchain_cache",
        Object(Schema(&[
            ("auto_prune", Value),
            ("max_age_days", Value),
            ("max_gb", Value),
        ])),
    ),
    (
        "tart_cache",
        Object(Schema(&[("max_gb", Value), ("max_age_days", Value)])),
    ),
    ("max_project_images", Value),
    ("projects", List(PROJECT)),
    ("accounts", List(ACCOUNT)),
    ("healing", Object(HEALING)),
    ("telemetry", Object(TELEMETRY)),
    ("alerts", Object(ALERTS)),
    (
        "image_updates",
        Object(Schema(&[
            ("mode", Value),
            ("check_interval_hours", Value),
            ("quiet_minutes", Value),
        ])),
    ),
    ("tasks", List(TASK)),
    ("placement", Object(PLACEMENT)),
    (
        "job_resources",
        Object(Schema(&[
            ("enabled", Value),
            ("max_cpus", Value),
            ("max_memory_gb", Value),
        ])),
    ),
    (
        "eta",
        Object(Schema(&[
            ("enabled", Value),
            ("lookback_days", Value),
            ("max_samples", Value),
            ("min_samples", Value),
        ])),
    ),
    ("tart_home", Value),
    ("container_app_root", Value),
    ("registry_cache_path", Value),
    ("toolchain_cache_path", Value),
]);

/// A message for every key of the document that the schema does not know, in the order of the file.
pub(crate) fn unknown_keys(document: &Node) -> Vec<String> {
    let mut found = Vec::new();
    ROOT.collect(document, "", &mut found);
    found
}

impl Schema {
    /// `prefix` is what comes before a key in messages: nothing at the top level.
    fn collect(&self, node: &Node, prefix: &str, found: &mut Vec<String>) {
        for (key, value) in named_entries(node).filter(|(key, _)| *key != "<<") {
            let path = format!("{prefix}{key}");
            match self.0.iter().find(|(known, _)| *known == key) {
                None if prefix.is_empty() && key.starts_with(USER_PREFIX) => {}
                None => {
                    let near = suggestion::closest(key, self.0.iter().map(|(known, _)| *known));
                    let hint = near.map(|near| format!(" — did you mean '{prefix}{near}'?"));
                    found.push(format!("unknown key '{path}'{}", hint.unwrap_or_default()));
                }
                Some((_, Value)) => {}
                Some((_, Object(schema))) => schema.collect(value, &format!("{path}."), found),
                Some((_, List(schema))) => {
                    for (index, item) in value.items().iter().enumerate() {
                        schema.collect(item, &format!("{path}[{index}]."), found);
                    }
                }
                Some((_, Map(schema))) => {
                    for (name, item) in named_entries(value) {
                        schema.collect(item, &format!("{path}.{name}."), found);
                    }
                }
            }
        }
    }
}

/// The entries of a mapping whose keys are text, as written: a `<<` is not followed. None for any other node.
fn named_entries(node: &Node) -> impl Iterator<Item = (&str, &Node)> {
    node.pairs()
        .iter()
        .filter_map(|(key, value)| key.text().map(|key| (key, &**value)))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::written::{self, HasKeys};
    use crate::yaml::{Decode, Path, parse};

    fn unknown(text: &str) -> Vec<String> {
        parse(text).unwrap().map_or_else(Vec::new, |node| unknown_keys(&node))
    }

    // ConfigUnknownKeysTests
    #[test]
    fn an_unknown_key_is_reported_with_the_nearest_known_one() {
        for (text, expected) in [
            (
                "max_runner: 4",
                "unknown key 'max_runner' — did you mean 'max_runners'?",
            ),
            (
                "max-runners: 4",
                "unknown key 'max-runners' — did you mean 'max_runners'?",
            ),
            (
                "runnersPerVM: 2",
                "unknown key 'runnersPerVM' — did you mean 'runners_per_vm'?",
            ),
            ("frobnicate: yes", "unknown key 'frobnicate'"),
            ("vm: {cpus: 4}", "unknown key 'vm.cpus' — did you mean 'vm.cpu'?"),
            ("vm: {x-note: 1}", "unknown key 'vm.x-note'"),
            (
                "accounts: [{scope: a}, {scop: a}]",
                "unknown key 'accounts[1].scop' — did you mean 'accounts[1].scope'?",
            ),
            (
                "runtimes: {routes: [{concent: true}]}",
                "unknown key 'runtimes.routes[0].concent' — did you mean 'runtimes.routes[0].consent'?",
            ),
            (
                "accounts: [{scale_set: {runner_grup: mine}}]",
                "unknown key 'accounts[0].scale_set.runner_grup' — did you mean 'accounts[0].scale_set.runner_group'?",
            ),
            (
                "projects: [{toolchains: {spec: []}}]",
                "unknown key 'projects[0].toolchains.spec' — did you mean 'projects[0].toolchains.specs'?",
            ),
            (
                "container: {pools: {big: {image: x, imag: y}}}",
                "unknown key 'container.pools.big.imag' — did you mean 'container.pools.big.image'?",
            ),
        ] {
            assert_eq!(unknown(text), [expected], "{text}");
        }
        assert_eq!(unknown("max_runner: 4\nlabelz: [a]").len(), 2);
    }

    #[test]
    fn notes_merges_and_names_the_user_picks_are_no_unknown_keys() {
        for text in [
            "",
            "just text",
            "x-common: &common {note: shared}\nvm: {<<: *common, cpu: 4}\n",
            "runtimes: {budget: {appleContainer: 0.5}}",
            "[a]: 1",
            "vm: 4\naccounts: 3\nplacement: {sizes: 3}",
        ] {
            assert_eq!(unknown(text), Vec::<String>::new(), "{text}");
        }
    }

    /// The keys that are decoded and the keys that are accepted are the same, and a wrong value is refused by its key.
    #[test]
    fn the_schema_has_every_key_that_is_read() {
        fn check<T: HasKeys + Decode>(schema: &Schema) {
            let mut known: Vec<&str> = schema.0.iter().map(|(key, _)| *key).collect();
            let mut read = T::KEYS.to_vec();
            known.sort_unstable();
            read.sort_unstable();
            assert_eq!(known, read);
            for key in T::KEYS {
                // Neither a value nor a list or mapping of any.
                let wrong = parse(&format!("{key}: [[]]")).unwrap().unwrap();
                let error = T::decode(&wrong, &Path::Root).err().unwrap().to_string();
                assert!(error.starts_with(key), "{key}: {error}");
            }
            let list = parse("[]").unwrap().unwrap();
            let error = T::decode(&list, &Path::Key(&Path::Root, "here")).err().unwrap();
            assert!(error.to_string().starts_with("here"), "{error}");
        }
        fn child<'a>(schema: &'a Schema, key: &str) -> &'a Schema {
            let mut children = schema.0.iter();
            let child = children.find_map(|(known, child)| match child {
                Object(schema) | List(schema) | Map(schema) if *known == key => Some(schema),
                _ => None,
            });
            child.unwrap()
        }
        check::<written::Config>(&ROOT);
        check::<written::Vm>(child(&ROOT, "vm"));
        check::<written::Reserve>(child(&ROOT, "reserve"));
        check::<written::CachePolicy>(child(&ROOT, "toolchain_cache"));
        check::<written::TartCache>(child(&ROOT, "tart_cache"));
        check::<written::ImageUpdates>(child(&ROOT, "image_updates"));
        check::<written::Eta>(child(&ROOT, "eta"));
        check::<written::Placement>(&PLACEMENT);
        check::<written::PlacementSize>(child(&PLACEMENT, "sizes"));
        check::<written::Task>(&TASK);
        check::<written::TaskSchedule>(child(&TASK, "schedule"));
        check::<written::Alerts>(&ALERTS);
        check::<written::Webhook>(&WEBHOOK);
        check::<written::Telemetry>(&TELEMETRY);
        check::<written::Healing>(&HEALING);
        check::<written::Ollama>(child(&HEALING, "ollama"));
        check::<written::Account>(&ACCOUNT);
        check::<written::Project>(&PROJECT);
        check::<written::ImageEntry>(&IMAGE);
        check::<written::Runtimes>(&RUNTIMES);
        check::<written::Route>(child(&RUNTIMES, "routes"));
        check::<written::TartRuntime>(child(&RUNTIMES, "tart"));
        check::<written::Docker>(&DOCKER);
        check::<written::HyperV>(&HYPERV);
        check::<written::Container>(&CONTAINER);
        check::<written::Pool>(&POOL);
        check::<written::DockerSetting>(child(&POOL, "docker"));
        check::<written::Toolchains>(child(&POOL, "toolchains"));
        check::<written::Release>(child(child(&POOL, "toolchains"), "releases"));
    }
}
