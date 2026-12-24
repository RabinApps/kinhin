//! The accounts on the forges.

use std::collections::BTreeMap;

record! {
    /// One `accounts:` entry.
    struct Account {
        name: String = "name",
        forge: String = "forge",
        scope: String = "scope",
        instance: String = "instance",
        labels: Vec<String> = "labels",
        allow_insecure_http: bool = "allow_insecure_http",
        scale_set: BTreeMap<String, String> = "scale_set",
        isolation: String = "isolation",
    }
}
