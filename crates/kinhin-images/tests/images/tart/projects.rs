//! Images for single projects: `ProjectImageBuilderTests` and `ProjectImageInvalidateTests` in Swift, without the queue,
//! which is the engine's.

use kinhin_domain::Timestamp;
use kinhin_images::{CacheOwner, ImageCache, ProjectBake, ProjectImageLimits};
use kinhin_testkit::os::Call;
use serde_json::Value;

use super::*;

const LIMIT: Duration = Duration::from_mins(45);
const NO_LIMITS: ProjectImageLimits = ProjectImageLimits {
    most: 0,
    max_age_days: 0,
};

fn project(spec: &str) -> ProjectBake {
    ProjectBake {
        base: TARGET.to_owned(),
        toolchains: ToolchainsConfig {
            specs: Some(vec![spec.to_owned()]),
            ..ToolchainsConfig::default()
        },
        cache: None,
    }
}

fn unix(seconds: f64) -> Timestamp {
    Timestamp::from_unix_seconds(seconds).unwrap()
}

impl Mac {
    async fn make(&self, bake: &ProjectBake) -> Result<(), ImageError> {
        let cancel = CancellationToken::new();
        self.images().prepare_project(bake, LIMIT, &gitea(), &cancel).await
    }

    async fn ready(&self) -> Vec<String> {
        let images = self.images().project_images(&CancellationToken::new()).await.unwrap();
        images.into_iter().map(|image| image.name).collect()
    }

    async fn prune(&self, limits: ProjectImageLimits, in_use: &[String]) -> Result<Vec<String>, ImageError> {
        let (in_use, cancel) = (in_use.iter().cloned().collect(), CancellationToken::new());
        // Long after everything here.
        let now = unix(4_000_000_000.0);
        self.images().prune_projects(limits, &in_use, now, &cancel).await
    }

    fn state(&self, name: &str) -> PathBuf {
        self.bench.disk.path().join("state").join(name)
    }

    /// Changes the records in the file `name`.
    fn rewrite(&self, name: &str, change: impl Fn(&mut Value)) {
        let mut records: Vec<Value> = serde_json::from_slice(&fs::read(self.state(name)).unwrap()).unwrap();
        records.iter_mut().for_each(change);
        fs::write(self.state(name), serde_json::to_vec(&records).unwrap()).unwrap();
    }
}

#[tokio::test]
async fn an_image_for_projects_is_a_clone_with_their_toolchains() {
    let mac = Mac::new();
    let (go, node) = (project("go@1.22.5"), project("node@22"));
    mac.make(&go).await.unwrap();
    let scripts = mac.fake.scripts();
    assert!(
        scripts
            .iter()
            .any(|script| script.contains("mise use --global 'go@1.22.5'"))
    );
    assert_eq!(mac.fake.changes()[0], "clone tahoe-base *");
    mac.make(&node).await.unwrap();
    // The same again takes the place of the one before.
    mac.make(&go).await.unwrap();
    assert_eq!(mac.ready().await, [node.name(), go.name()]);
    let logged = mac.logged();
    for text in [
        format!("baking project image {} from tahoe-base", go.name()),
        format!("project image {} is ready", go.name()),
    ] {
        assert!(logged.contains(&text), "{text}: {logged}");
    }
}

#[tokio::test]
async fn an_image_with_a_cache_fills_it_and_says_so_to_its_vms() {
    let mac = Mac::new();
    let plain = project("node@22");
    let cached = ProjectBake {
        cache: Some(CacheOwner {
            server: "github".to_owned(),
            name: "acme/api".to_owned(),
        }),
        ..plain.clone()
    };
    mac.make(&plain).await.unwrap();
    assert!(!mac.fake.scripts().iter().any(|script| script.contains("kinhin-cache")));
    mac.make(&cached).await.unwrap();
    let scripts = mac.fake.scripts();
    let install = scripts.iter().find(|script| script.contains("kinhin-cache")).unwrap();
    assert!(install.find("NPM_CONFIG_CACHE") < install.find("mise use"), "{install}");
    let folder = mac.bench.disk.path().join("toolchain-cache").join(cached.key());
    assert!(folder.is_dir());

    let records = mac.bench.baked.projects();
    let expected = ImageCache {
        key: cached.key(),
        toolchains: ToolchainsConfig {
            brew: Some(Vec::new()),
            stacks: Some(Vec::new()),
            ..cached.toolchains.clone()
        },
    };
    assert_eq!(records.cache_of(&cached.name()).await, Some(expected));
    assert_eq!(records.cache_of(&plain.name()).await, None);
    // An earlier kinhin let several repositories have one.
    mac.rewrite("project-images.json", |record| {
        record.as_object_mut().unwrap().remove("cacheOwner");
    });
    assert_eq!(records.cache_of(&cached.name()).await, None);
}

#[tokio::test]
async fn an_image_that_is_not_finished_is_not_there() {
    let mac = Mac::new();
    mac.fake.on("mise use", Reply::fails(1, "no such tool"));
    let error = mac.make(&project("go")).await.unwrap_err().to_string();
    assert!(
        error.contains("managed toolchain install failed: no such tool"),
        "{error}"
    );
    assert!(mac.ready().await.is_empty());
    assert_eq!(mac.fake.vms(), [BASE, TARGET]);
    assert!(mac.bench.baked.projects().all().await.is_empty());
}

#[tokio::test]
async fn an_image_needs_a_time_that_can_be_written_down() {
    let mut mac = Mac::new();
    mac.bench.tools.clock = Arc::new(WrongClock);
    assert!(matches!(mac.make(&project("go")).await, Err(ImageError::Clock(_))));
    assert_eq!(mac.fake.changes(), Vec::<String>::new());
}

// testInvalidateBaseDeletesOnlyThatBasesDerivedImages, which a newer base does by itself here
#[tokio::test]
async fn an_image_is_of_no_use_without_its_vm_or_with_an_older_base() {
    let mac = Mac::new();
    let (go, node) = (project("go"), project("node"));
    for bake in [&go, &node] {
        mac.make(bake).await.unwrap();
    }
    mac.fake.simulate(&["delete", &node.name()], "");
    assert_eq!(mac.ready().await, [go.name()]);
    mac.prepare(&order()).await.unwrap();
    mac.rewrite("baked-images.json", |record| {
        record["bakedAt"] = "2020-01-01T00:00:00Z".into();
    });
    assert_eq!(mac.ready().await, [go.name()]);
    mac.rewrite("baked-images.json", |record| {
        record["bakedAt"] = "2220-01-01T00:00:00Z".into();
    });
    assert!(mac.ready().await.is_empty());

    mac.fake.on("list", Reply::fails(1, "broken"));
    let images = mac.images();
    assert!(images.project_images(&CancellationToken::new()).await.is_err());
}

// testTouchPersistsOnlyWhenTheStampIsStale
#[tokio::test]
async fn the_use_of_an_image_is_written_down_now_and_then() {
    let mac = Mac::new();
    let (go, node) = (project("go"), project("node"));
    for bake in [&go, &node] {
        mac.make(bake).await.unwrap();
    }
    let projects = mac.bench.baked.projects();
    let old = "2020-01-01T00:00:00Z";
    mac.rewrite("project-images.json", |record| record["lastUsedAt"] = old.into());
    let old = Timestamp::parse_iso8601(old).unwrap();
    let last_used = async || -> Vec<bool> {
        let records = projects.all().await.into_iter();
        records.map(|record| record.last_used_at.timestamp() != old).collect()
    };
    let names = BTreeSet::from([go.name()]);
    projects.used(names.clone(), unix(old.unix_seconds() + 60.0)).await;
    assert_eq!(last_used().await, [false, false]);
    projects.used(names, unix(old.unix_seconds() + 700.0)).await;
    assert_eq!(last_used().await, [true, false]);
}

#[tokio::test]
async fn images_beyond_the_limit_are_removed_but_none_in_use() {
    let mac = Mac::new();
    let bakes = ["go", "node", "bun"].map(project);
    for bake in &bakes {
        mac.make(bake).await.unwrap();
    }
    let [go, node, bun] = bakes.map(|bake| bake.name());
    let one = ProjectImageLimits { most: 1, ..NO_LIMITS };
    assert!(mac.prune(NO_LIMITS, &[]).await.unwrap().is_empty());
    assert_eq!(
        mac.prune(one, &[go.clone(), bun.clone()]).await.unwrap(),
        std::slice::from_ref(&node)
    );
    assert!(mac.logged().contains(&format!("pruned project image {node}")));
    assert_eq!(mac.ready().await, [go.clone(), bun.clone()]);
    // One that Tart does not remove is still kinhin's.
    mac.fake.on("delete tahoe-base-", Reply::fails(1, "busy"));
    let old = ProjectImageLimits {
        max_age_days: 1,
        ..NO_LIMITS
    };
    let error = mac.prune(old, &[]).await.unwrap_err();
    assert!(
        matches!(&error, ImageError::Deletion(names) if names.len() == 2),
        "{error}"
    );
    assert_eq!(mac.ready().await, [go, bun]);
}

#[tokio::test]
async fn an_image_for_projects_is_no_leftover() {
    let mac = Mac::new();
    let go = project("go");
    mac.make(&go).await.unwrap();
    let cancel = CancellationToken::new();
    let installed = mac
        .images()
        .installed(&[order()], &InstanceNaming::default(), &cancel)
        .await;
    let installed = installed.unwrap();
    let found = installed.iter().find(|image| image.name == go.name()).unwrap();
    assert!(found.is_owned && found.is_configured);
    assert_eq!(found.toolchains, ["go"]);
    assert!(plan_prune(&installed).is_empty());
    // The user may still remove it, and then it is forgotten.
    mac.images().remove(&[go.name()], &cancel).await.unwrap();
    assert!(mac.bench.baked.projects().all().await.is_empty());
    assert!(!mac.fake.vms().contains(&go.name()));
}

#[tokio::test]
async fn a_record_that_cannot_be_written_only_costs_another_bake() {
    let mac = Mac::new();
    mac.bench.files.fail(Call::Rename, 2, io::ErrorKind::PermissionDenied);
    mac.make(&project("go")).await.unwrap();
    assert!(mac.ready().await.is_empty());
    let logged = mac.bench.logged().join("\n");
    assert!(
        logged.contains("persisting 1 project image record(s) failed"),
        "{logged}"
    );
}
