//! `ToolchainImageKeyTests` and the parts of `ProjectImageStoreTests` that need no file.

use super::*;

fn list(values: &[&str]) -> Vec<String> {
    values.iter().map(|value| (*value).to_owned()).collect()
}

fn bake(specs: &[&str]) -> ProjectBake {
    ProjectBake {
        base: "tahoe-base".to_owned(),
        toolchains: ToolchainsConfig {
            specs: Some(list(specs)),
            ..ToolchainsConfig::default()
        },
        cache: None,
    }
}

fn at(days: u32) -> Timestamp {
    Timestamp::from_unix_seconds(f64::from(days) * DAY_SECONDS).unwrap()
}

/// An image that was last used on this day.
fn image(key: &str, day: u32) -> ProjectImage {
    ProjectImage {
        name: format!("base-{key}"),
        key: key.to_owned(),
        base: "base".to_owned(),
        ..ProjectImage::new(&bake(&[]), at(0).into(), at(day).into())
    }
}

const OLD: &str = "p00000000000000aa";
const MIDDLE: &str = "p00000000000000bb";
const NEW: &str = "p00000000000000cc";

// testTheKeyOfASetWithoutACacheIsPinned, testOrderAndCaseDoNotMatter, testShapeAndName, testEveryKeyIsTooLongToGrind
#[test]
fn the_key_is_the_one_of_swift() {
    let pinned = bake(&["go@1.22.5", "node@22"]);
    assert_eq!(pinned.key(), "p292606be76618bac");
    assert_eq!(pinned.name(), "tahoe-base-p292606be76618bac");
    assert_eq!(bake(&[" Node@22", "go@1.22.5"]).key(), pinned.key());
}

fn owner(bake: &mut ProjectBake, server: &str, name: &str) {
    let (server, name) = (server.to_owned(), name.to_owned());
    bake.cache = Some(CacheOwner { server, name });
}

fn release(bake: &mut ProjectBake, settings: ReleaseSettings) {
    bake.toolchains.releases = Some([("trimtest".to_owned(), settings)].into());
}

// testVersionBaseAndStacksChangeTheKey, testASharedCacheKeyBelongsToOneRepository
#[test]
fn everything_that_makes_another_image_makes_another_key() {
    let change = |change: fn(&mut ProjectBake)| {
        let mut bake = bake(&["go@1.22.5"]);
        change(&mut bake);
        bake.key()
    };
    let keys = [
        change(|_| {}),
        change(|bake| bake.base = "other".to_owned()),
        change(|bake| bake.toolchains.specs = Some(list(&["go@1.23.4"]))),
        change(|bake| bake.toolchains.brew = Some(list(&["go@1.22.5"]))),
        change(|bake| bake.toolchains.stacks = Some(list(&["vercel"]))),
        change(|bake| owner(bake, "github", "acme/api")),
        change(|bake| owner(bake, "github", "acme/web")),
        change(|bake| owner(bake, "git.example.com", "acme/api")),
        change(|bake| release(bake, ReleaseSettings::default())),
        change(|bake| {
            let repository = Some("me/fork".to_owned());
            release(
                bake,
                ReleaseSettings {
                    repository,
                    ..ReleaseSettings::default()
                },
            );
        }),
    ];
    let different: BTreeSet<_> = keys.iter().collect();
    assert_eq!(different.len(), keys.len(), "{keys:?}");
    // Two parts with nothing in common, whose texts are.
    assert_ne!(
        change(|bake| owner(bake, "s", "a/b-c")),
        change(|bake| owner(bake, "s", "a-b/c"))
    );
}

#[test]
fn only_the_name_of_an_image_for_projects_has_a_base() {
    for (name, base) in [
        ("tahoe-base-p292606be76618bac", Some("tahoe-base")),
        ("a-p1-p292606be76618bac", Some("a-p1")),
        ("tahoe-base-p292606be", None),
        ("tahoe-base-p292606be76618baC", None),
        ("tahoe-base-292606be76618bac", None),
        ("-p292606be76618bac", None),
        ("tahoe-base", None),
    ] {
        assert_eq!(project_image_base(name), base, "{name}");
    }
}

#[test]
fn the_summary_names_everything_in_the_image() {
    let mut bake = bake(&["go@1.22.5", "node@20"]);
    bake.toolchains.brew = Some(list(&["wget"]));
    bake.toolchains.stacks = Some(list(&["flutter"]));
    assert_eq!(bake.summary(), "go@1.22.5, node@20, wget, stack:flutter");
}

fn prune(images: &[ProjectImage], most: usize, max_age_days: u32, in_use: &[&str], day: u32) -> Vec<String> {
    let in_use = in_use.iter().map(|key| format!("base-{key}")).collect();
    let limits = ProjectImageLimits { most, max_age_days };
    let doomed = plan_project_prune(images, limits, &in_use, at(day)).into_iter();
    doomed.map(|name| name.trim_start_matches("base-").to_owned()).collect()
}

// testPruneRemovesLeastRecentlyUsedBeyondLimitAndSkipsProtected, testPruneByAge
#[test]
fn what_was_not_used_the_longest_goes_first() {
    let images = [image(NEW, 9), image(OLD, 1), image(MIDDLE, 5)];
    assert_eq!(prune(&images, 2, 0, &[], 100), [OLD]);
    assert_eq!(prune(&images, 1, 0, &[], 100), [OLD, MIDDLE]);
    assert_eq!(prune(&images, 2, 0, &[OLD], 100), [MIDDLE]);
    assert!(prune(&images, 1, 0, &[OLD, MIDDLE, NEW], 100).is_empty());
    assert!(prune(&images, 3, 0, &[], 100).is_empty());
    assert!(prune(&images, 0, 0, &[], 100).is_empty(), "no limit at all");
    assert_eq!(prune(&images, 0, 5, &[], 10), [OLD]);
    assert_eq!(prune(&images, 1, 5, &[], 10), [OLD, MIDDLE]);
}

// testPruneRemovesImagesWithAnOutdatedKey
#[test]
fn an_image_with_an_old_key_goes_and_one_of_somebody_else_stays() {
    let foreign = ProjectImage {
        name: "my-own-image".to_owned(),
        ..image(NEW, 1)
    };
    let images = [image("p292606be", 9), image("p3a9f12c4", 9), image(NEW, 9), foreign];
    assert_eq!(prune(&images, 8, 30, &["p3a9f12c4"], 9), ["p292606be"]);
    assert_eq!(prune(&images, 1, 30, &[], 60), ["p292606be", "p3a9f12c4", NEW]);
}

#[test]
fn the_file_is_the_one_of_swift() {
    let text = include_str!("../../../../Tests/Fixtures/state/project-images.json");
    let images: Vec<ProjectImage> = serde_json::from_str(text).unwrap();
    let written = serde_json::to_value(&images).unwrap();
    assert_eq!(written, serde_json::from_str::<serde_json::Value>(text).unwrap());
    let owner = CacheOwner {
        server: "github".to_owned(),
        name: "acme/api".to_owned(),
    };
    let shared = ProjectBake {
        cache: Some(owner),
        ..bake(&["go"])
    };
    let shared = serde_json::to_value(ProjectImage::new(&shared, at(1).into(), at(2).into())).unwrap();
    assert_eq!(shared["shareCache"], true);
    assert_eq!(shared["cacheOwner"]["name"], "acme/api");
    assert_eq!(shared["createdAt"], "1970-01-02T00:00:00Z");
}

/// `CacheRepositoryTests`: what is the same for a person is the same here, and a login is no part of it.
#[test]
fn a_cache_belongs_to_a_repository_on_a_server() {
    for (server, expected) in [
        ("github", "github"),
        ("https://git.example.com", "git.example.com"),
        ("https://me:secret@Git.Example.com:8443/", "git.example.com:8443"),
        ("http://example.com/git/?tab=a#top", "example.com/git"),
    ] {
        let owner = CacheOwner::new(server, " Acme/API ");
        assert_eq!((owner.server.as_str(), owner.name.as_str()), (expected, "acme/api"));
    }
}

#[test]
fn only_what_has_the_shape_of_a_key_is_one() {
    assert!(is_project_key(OLD));
    for other in [
        "",
        "p",
        "p00000000000000a",
        "p00000000000000aaa",
        "x00000000000000aa",
        "p00000000000000AG",
        "photos",
    ] {
        assert!(!is_project_key(other), "{other}");
    }
}
