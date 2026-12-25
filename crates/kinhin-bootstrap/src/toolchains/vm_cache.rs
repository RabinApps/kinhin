//! The shared toolchain cache in a VM of Tart. `tartCachePrefix` in `RunnerBootstrap+TartLinux.swift`.

use kinhin_domain::ToolchainsConfig;

use super::mac::Selection;
use crate::container::cache_exports;
use crate::template::render;

const MOUNT: &str = include_str!("../scripts/toolchains/vm-cache.sh");

/// What `tart run --dir` calls the folder of the cache. A VM finds it by that name.
pub const VM_CACHE_SHARE: &str = "kinhin-cache";

/// Points the caches of `toolchains` at the folder that the VM shares with the Mac, when there is one. It goes before what
/// installs them and before the registration of the runners. The guest finds out its system by itself, so the variables of
/// both are set: those of Homebrew mean nothing on Linux. Empty when none of the tools has a cache.
#[must_use]
pub fn vm_cache_prefix(toolchains: &ToolchainsConfig) -> String {
    let caches = Selection::new(toolchains).caches();
    if caches.is_empty() {
        return String::new();
    }
    let mount = render(MOUNT, &[("share", VM_CACHE_SHARE)]);
    format!("{mount}\n{}", cache_exports(&caches, "$KINHIN_CACHE_ROOT"))
}
