//! The keys that move large folders to another disk.

use kinhin_config::Storage;

use crate::support::{assert_loads, assert_refused, config};

// Swift: StorageConfigTests.testTheFourPathsParseAndLoseATrailingSlash.
#[test]
fn paths_are_kept_without_needless_slashes() {
    let config = config(
        "tart_home: /Volumes/Storage/tart/\ncontainer_app_root: ' /Volumes//Storage/container '\nregistry_cache_path: \
         /Volumes/Storage/kinhin/registry-cache\ntoolchain_cache_path: /Volumes/Storage/kinhin/toolchain-cache",
    );
    let path = |path: &str| Some(path.to_owned());
    let expected = Storage {
        tart_home: path("/Volumes/Storage/tart"),
        container_app_root: path("/Volumes/Storage/container"),
        registry_cache_path: path("/Volumes/Storage/kinhin/registry-cache"),
        toolchain_cache_path: path("/Volumes/Storage/kinhin/toolchain-cache"),
    };
    assert_eq!(config.storage, expected);
    let named = config
        .storage
        .configured()
        .map(|(place, path)| (place.key(), path.to_owned()));
    let named: Vec<_> = named.collect();
    let of = |key, path: &str| (key, std::path::PathBuf::from(path));
    assert_eq!(
        named,
        [
            of("tart_home", "/Volumes/Storage/tart"),
            of("container_app_root", "/Volumes/Storage/container"),
            of("registry_cache_path", "/Volumes/Storage/kinhin/registry-cache"),
            of("toolchain_cache_path", "/Volumes/Storage/kinhin/toolchain-cache"),
        ]
    );
    assert_eq!(Storage::default().configured().count(), 0);
}

// Swift: StorageConfigTests' rejections.
#[test]
fn a_path_has_to_be_absolute_and_clear() {
    assert_refused(&[
        (
            "tart_home: ''",
            "tart_home must not be empty (remove the key to use the default location)",
        ),
        (
            "toolchain_cache_path: '  '",
            "toolchain_cache_path must not be empty (remove the key to use the default location)",
        ),
        (
            "tart_home: tart",
            "tart_home must be an absolute path starting with /, got 'tart'",
        ),
        (
            "container_app_root: ~/container",
            "container_app_root must be an absolute path; write the home folder out (container_app_root: /Users/…)",
        ),
        (
            "registry_cache_path: /Volumes/Storage/../cache",
            "registry_cache_path must not contain '.' or '..' components, got '/Volumes/Storage/../cache'",
        ),
        (
            "registry_cache_path: /Volumes/./cache",
            "registry_cache_path must not contain '.' or '..' components, got '/Volumes/./cache'",
        ),
        ("tart_home: /", "tart_home must not be the root directory /"),
        (
            "container_app_root: /Volumes/Storage",
            "container_app_root must be a directory on the volume, not the volume itself; use \
             /Volumes/Storage/<folder>",
        ),
        ("tart_home: \"/a\\nb\"", "tart_home must be a single-line path"),
        (
            "toolchain_cache_path: '/a:b'",
            "toolchain_cache_path must not contain ':' or control characters, got '/a:b'",
        ),
        (
            "toolchain_cache_path: \"/a\\tb\"",
            "toolchain_cache_path must not contain ':' or control characters, got '/a	b'",
        ),
    ]);
}

// Swift: StorageConfigTests.testTwoKeysCannotShareOrNestADirectory, testSiblingsWithACommonPrefixAreNotNested.
#[test]
fn no_folder_is_in_another() {
    assert_loads(&["tart_home: /Volumes/S/tart\ntoolchain_cache_path: /Volumes/S/tart-cache"]);
    assert_refused(&[
        (
            "tart_home: /Volumes/S/x\ncontainer_app_root: /Volumes/S/x/",
            "tart_home and container_app_root are the same directory (/Volumes/S/x); give each its own directory",
        ),
        (
            "container_app_root: /Volumes/S/c\nregistry_cache_path: /Volumes/S/c/registry",
            "registry_cache_path (/Volumes/S/c/registry) is inside container_app_root (/Volumes/S/c); give each its \
             own sibling directory under /Volumes/S/",
        ),
        (
            "tart_home: /a/b\ntoolchain_cache_path: /a",
            "tart_home (/a/b) is inside toolchain_cache_path (/a); give each its own sibling directory under /",
        ),
    ]);
}
