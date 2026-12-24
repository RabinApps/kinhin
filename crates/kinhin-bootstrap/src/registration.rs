//! Which script registers a forge's runners in a guest.

use kinhin_domain::{ForgeId, ForgeRegistration, RegistrationGuest, RegistrationRequest, Secret};

use crate::{BootstrapError, azure, bitbucket, buildkite, gitea, github, gitlab};

/// The script that registers and starts the runners of `request` in a `guest`. It holds the registration token: send it
/// over standard input, never as an argument.
///
/// It is only the forge's part. A runtime puts what it needs before it: the Docker scripts of
/// [`container`](crate::container) and [`container::cache_prefix`](crate::container::cache_prefix). It also refuses a
/// route whose runner stays outside the guest, which no script registers.
///
/// # Errors
/// [`BootstrapError::MissingJitConfig`] for a runner of a GitHub scale set that got none.
/// What GitLab cannot do: [`BootstrapError::StrictGitLabShares`] and [`BootstrapError::MissingRunnerToken`]. What Azure
/// DevOps and Bitbucket cannot: [`BootstrapError::StrictAzureShares`], [`BootstrapError::StrictBitbucket`] and
/// [`BootstrapError::MissingBitbucketBundle`].
/// [`BootstrapError::SharedBuildkiteJob`] for several Buildkite agents with the token of one job.
/// [`BootstrapError::NotPorted`] for a forge or a guest that has no script here. The host itself never has one, see [`host_registration`](crate::host_registration).
pub fn registration_script(
    request: &RegistrationRequest<'_>,
    guest: RegistrationGuest,
) -> Result<Secret<String>, BootstrapError> {
    let forge = request.forge.credentials().forge;
    let script = match (forge, guest) {
        (ForgeId::Gitea | ForgeId::Forgejo, RegistrationGuest::LinuxContainer) => {
            gitea::container_registration_script(request)
        }
        // A scale set registers its runners itself, and hands out what they start with.
        (ForgeId::GitHub, RegistrationGuest::LinuxContainer)
            if request.forge.registration() == ForgeRegistration::JitConfig =>
        {
            github::jit::container_registration_script(request)?
        }
        (ForgeId::GitHub, RegistrationGuest::LinuxContainer) => github::container_registration_script(request),
        (ForgeId::GitLab, RegistrationGuest::LinuxContainer) => gitlab::container_registration_script(request)?,
        (ForgeId::Buildkite, RegistrationGuest::LinuxContainer) => buildkite::container_registration_script(request)?,
        (ForgeId::AzureDevOps, RegistrationGuest::LinuxContainer) => azure::container_registration_script(request)?,
        (ForgeId::Bitbucket, RegistrationGuest::LinuxContainer) => bitbucket::container_registration_script(request)?,
        _ => return Err(BootstrapError::NotPorted { forge, guest }),
    };
    Ok(Secret::new(script))
}

/// The names of the instance's runners. The fleet looks for a single one under the instance's own name.
pub(crate) fn runner_names(request: &RegistrationRequest<'_>) -> Vec<String> {
    match request.runner_count {
        0 | 1 => vec![request.instance.to_string()],
        count => (1..=count)
            .map(|index| format!("{}-r{index}", request.instance))
            .collect(),
    }
}
