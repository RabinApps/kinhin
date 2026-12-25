//! What a Tart image can be made from.

/// The Linux images among those Cirrus Labs publishes for Tart, each with what the user calls it.
pub const LINUX_VM_IMAGES: [(&str, &str); 3] = [
    ("Ubuntu (latest)", "ghcr.io/cirruslabs/ubuntu:latest"),
    ("Debian (latest)", "ghcr.io/cirruslabs/debian:latest"),
    ("Fedora (latest)", "ghcr.io/cirruslabs/fedora:latest"),
];

/// Whether `reference`, which may pin a digest, is one of the Linux images known to kinhin. It cannot tell what is in
/// another image, so that counts as macOS.
#[must_use]
pub fn is_linux(reference: &str) -> bool {
    let image = split_digest(reference).0;
    LINUX_VM_IMAGES.iter().any(|(_, known)| *known == image)
}

/// Why a Tart image cannot be made from `reference`, or `None` when it can as far as its text tells. It becomes an
/// argument of `tart clone`, so it may not read as an option or as several arguments.
pub(crate) fn problem(reference: &str) -> Option<&'static str> {
    let is_hex = |byte: u8| matches!(byte, b'0'..=b'9' | b'a'..=b'f');
    let is_digest = |digest: &str| digest.len() == 64 && digest.bytes().all(is_hex);
    crate::oci::problem(reference).or_else(|| {
        split_digest(reference)
            .1
            .is_some_and(|digest| !is_digest(digest))
            .then_some("must end with a sha256 digest of 64 lowercase hex characters (sha256:<hex>)")
    })
}

/// `reference` without the digest it pins, and the digest.
fn split_digest(reference: &str) -> (&str, Option<&str>) {
    match reference.split_once("@sha256:") {
        Some((image, digest)) => (image, Some(digest)),
        None => (reference, None),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_the_known_linux_images_are_linux() {
        let pinned = "ghcr.io/cirruslabs/ubuntu:latest@sha256:0";
        for (reference, expected) in [
            ("ghcr.io/cirruslabs/debian:latest", true),
            (pinned, true),
            ("ghcr.io/cirruslabs/macos-tahoe-base:latest", false),
            ("my-ubuntu", false),
        ] {
            assert_eq!(is_linux(reference), expected, "{reference}");
        }
    }

    #[test]
    fn a_reference_must_be_one_argument_with_a_whole_digest() {
        let digest = "0123456789abcdef".repeat(4);
        let broken = Some("must end with a sha256 digest of 64 lowercase hex characters (sha256:<hex>)");
        for (reference, expected) in [
            ("my-vm".to_owned(), None),
            (format!("a/b@sha256:{digest}"), None),
            (format!("a/b@sha256:{}", digest.to_uppercase()), broken),
            ("a/b@sha256:".to_owned(), broken),
            (String::new(), Some("must not be empty")),
            ("-x".to_owned(), Some("must not start with '-'")),
            ("a b".to_owned(), Some("must not contain spaces")),
        ] {
            assert_eq!(problem(&reference), expected, "{reference}");
        }
    }
}
