//! Which version of an image a registry serves now. Ported from `RegistryDigestResolver.swift`: the anonymous half of the
//! Docker Registry API. kinhin never signs in to a registry.

use reqwest::Method;
use reqwest::header::{ACCEPT, AUTHORIZATION, HeaderMap, HeaderValue};
use serde::Deserialize;

use crate::ImageError;
use crate::web::ask;

const DOCKER_HUB: [&str; 3] = ["docker.io", "index.docker.io", "registry-1.docker.io"];
/// Everything a tag can name. A registry answers 404 for a kind that is not listed.
const MANIFESTS: &str = "application/vnd.oci.image.index.v1+json, application/vnd.oci.image.manifest.v1+json, \
                         application/vnd.docker.distribution.manifest.list.v2+json, \
                         application/vnd.docker.distribution.manifest.v2+json";

/// The parts of the name of an image.
#[derive(Debug, PartialEq, Eq)]
pub(crate) struct Reference {
    /// The server with the images.
    pub(crate) host: String,
    pub(crate) repository: String,
    tag: String,
    /// The server that lets a reader in, and what it calls the first one.
    token_host: String,
    service: String,
}

impl Reference {
    /// Like Docker: the first part is a server only when it looks like one, and everything else is on Docker Hub, where
    /// `ubuntu` is short for `library/ubuntu`.
    pub(crate) fn parse(reference: &str) -> Result<Self, ImageError> {
        if reference.contains('@') {
            return Err(unusable(
                reference,
                "already digest-pinned — there is nothing to resolve",
            ));
        }
        // A colon before the last slash is that of a port.
        let name_start = reference.rfind('/').map_or(0, |slash| slash + 1);
        let colon = reference.rfind(':').filter(|colon| *colon >= name_start);
        let (name, tag) = colon.map_or((reference, "latest"), |colon| {
            let (name, tag) = reference.split_at(colon);
            (name, tag.trim_start_matches(':'))
        });
        if name.is_empty() || tag.is_empty() {
            return Err(unusable(reference, "expected <registry>/<repo>:<tag>"));
        }
        let (host, repository) = match name.split_once('/') {
            Some((host, rest)) if DOCKER_HUB.contains(&host) => (None, rest),
            Some((host, rest)) if host.contains(['.', ':']) || host == "localhost" => (Some(host), rest),
            _ => (None, name),
        };
        let library = if host.is_none() && !repository.contains('/') {
            "library/"
        } else {
            ""
        };
        Ok(Self {
            host: host.unwrap_or("registry-1.docker.io").to_owned(),
            repository: format!("{library}{repository}"),
            tag: tag.to_owned(),
            token_host: host.unwrap_or("auth.docker.io").to_owned(),
            service: host.unwrap_or("registry.docker.io").to_owned(),
        })
    }
}

/// The registries.
#[derive(Clone, Copy, Debug, Default)]
pub struct Registry;

impl Registry {
    /// The version that `reference` stands for now: `sha256:…`.
    ///
    /// # Errors
    /// [`ImageError::NotOnRegistry`] when it is not public there, and [`ImageError::MalformedFeed`] when the registry
    /// does not say.
    pub async fn digest(self, reference: &str) -> Result<String, ImageError> {
        let image = Reference::parse(reference)?;
        let token = token(&image).await?;
        manifest_digest(&image, &token).await
    }
}

async fn token(image: &Reference) -> Result<HeaderValue, ImageError> {
    #[derive(Deserialize)]
    struct Payload {
        token: String,
    }
    let Reference {
        host,
        repository,
        token_host,
        service,
        ..
    } = image;
    let feed = format!("{host}/{repository}");
    let root = root(token_host);
    let url = format!("{root}/token?service={service}&scope=repository:{repository}:pull");
    let answer = ask(Method::GET, &url, HeaderMap::new())
        .await
        .map_err(|why| unusable(&feed, &format!("token endpoint unreachable: {why}")))?;
    if !answer.status.is_success() {
        let why = format!("token endpoint answered HTTP {}", answer.status.as_u16());
        return Err(unusable(&feed, &why));
    }
    let payload = serde_json::from_slice::<Payload>(&answer.body).ok();
    let token = payload.filter(|payload| !payload.token.is_empty());
    // A token that no header can hold is none.
    let header = token.and_then(|payload| HeaderValue::from_str(&format!("Bearer {}", payload.token)).ok());
    header.ok_or_else(|| unusable(&feed, "token endpoint returned no token"))
}

/// Asks only for the headers: the digest is one of them.
async fn manifest_digest(image: &Reference, token: &HeaderValue) -> Result<String, ImageError> {
    let Reference {
        host, repository, tag, ..
    } = image;
    let reference = format!("{host}/{repository}:{tag}");
    let url = format!("{}/v2/{repository}/manifests/{tag}", root(host));
    let headers = HeaderMap::from_iter([
        (AUTHORIZATION, token.clone()),
        (ACCEPT, HeaderValue::from_static(MANIFESTS)),
    ]);
    let answer = ask(Method::HEAD, &url, headers)
        .await
        .map_err(|why| unusable(&reference, &format!("registry unreachable: {why}")))?;
    match answer.status.as_u16() {
        // A reader without an account may not know whether it is private or not there. A 404 is a failure: then the
        // repository exists.
        401 | 403 => Err(ImageError::NotOnRegistry {
            reference,
            host: host.clone(),
        }),
        200..=299 => {
            let digest = answer.headers.get("Docker-Content-Digest");
            let digest = digest
                .and_then(|digest| digest.to_str().ok())
                .filter(|digest| is_digest(digest));
            let missing = || unusable(&reference, "registry did not report a Docker-Content-Digest header");
            digest.map(str::to_owned).ok_or_else(missing)
        }
        status => Err(unusable(&reference, &format!("registry answered HTTP {status}"))),
    }
}

/// Whether `text` is a digest and nothing else: it becomes part of an argument for Docker.
pub(crate) fn is_digest(text: &str) -> bool {
    let digits = text.strip_prefix("sha256:");
    digits.is_some_and(|digits| !digits.is_empty() && digits.bytes().all(|byte| byte.is_ascii_hexdigit()))
}

/// The address of a server. One on this machine rarely has a certificate, so Docker does not ask it for one either.
fn root(host: &str) -> String {
    let name = host.split_once(':').map_or(host, |(name, _)| name);
    let is_local = name == "localhost" || name.starts_with("127.");
    let scheme = if is_local { "http" } else { "https" };
    format!("{scheme}://{host}")
}

fn unusable(feed: &str, why: &str) -> ImageError {
    ImageError::MalformedFeed {
        feed: feed.to_owned(),
        why: why.to_owned(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    // RegistryDigestResolverTests: testParse…
    #[test]
    fn a_name_is_read_as_docker_reads_it() {
        let parse = |name: &str| {
            let image = Reference::parse(name).unwrap();
            [image.host, image.repository, image.tag, image.token_host, image.service].join(" ")
        };
        let hub = |rest: &str| format!("registry-1.docker.io {rest} auth.docker.io registry.docker.io");
        assert_eq!(parse("ubuntu"), hub("library/ubuntu latest"));
        assert_eq!(parse("docker.io/library/ubuntu:24.04"), hub("library/ubuntu 24.04"));
        assert_eq!(parse("acme/app:1"), hub("acme/app 1"));
        assert_eq!(parse("ghcr.io/a/b/c:x"), "ghcr.io a/b/c x ghcr.io ghcr.io");
        assert_eq!(
            parse("localhost:5000/runner"),
            "localhost:5000 runner latest localhost:5000 localhost:5000"
        );
        assert_eq!(parse("localhost/runner:2"), "localhost runner 2 localhost localhost");
        for name in ["", ":1", "ubuntu:", "ubuntu@sha256:aa"] {
            assert!(Reference::parse(name).is_err());
        }
    }

    #[test]
    fn only_this_machine_is_asked_without_a_certificate() {
        assert_eq!(root("ghcr.io"), "https://ghcr.io");
        assert_eq!(root("localhost"), "http://localhost");
        assert_eq!(root("127.0.0.1:5000"), "http://127.0.0.1:5000");
        assert_eq!(root("127-0.example:5000"), "https://127-0.example:5000");
    }
}
