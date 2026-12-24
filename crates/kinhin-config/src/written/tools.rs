//! What images have installed, and the caches it comes from.

use std::collections::BTreeMap;

record! {
    /// `toolchains:`, at the top level or for one image, pool or project.
    struct Toolchains {
        specs: Vec<String> = "specs",
        brew: Vec<String> = "brew",
        stacks: Vec<String> = "stacks",
        releases: BTreeMap<String, Release> = "releases",
        cache: CachePolicy = "cache",
    }
}

record! {
    /// One `toolchains.releases:` entry.
    struct Release {
        checksum: String = "checksum",
        repository: String = "repository",
        base_url: String = "base_url",
    }
}

record! {
    /// `toolchain_cache:`.
    struct CachePolicy {
        auto_prune: bool = "auto_prune",
        max_age_days: i64 = "max_age_days",
        max_gb: i64 = "max_gb",
    }
}

record! {
    /// `tart_cache:`.
    struct TartCache {
        max_gb: i64 = "max_gb",
        max_age_days: i64 = "max_age_days",
    }
}

record! {
    /// One `projects:` entry.
    struct Project {
        pattern: String = "pattern",
        repo_file: bool = "repo_file",
        toolchains: Toolchains = "toolchains",
        share_cache: bool = "share_cache",
        isolation: String = "isolation",
    }
}
