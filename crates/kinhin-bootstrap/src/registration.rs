//! Which script registers a forge's runners in a guest.

use kinhin_domain::{ForgeId, ForgeRegistration, RegistrationGuest, RegistrationRequest, Secret};

use crate::guest::Guest;
use crate::{BootstrapError, azure, bitbucket, buildkite, gitea, github, gitlab, relay, windows};

/// The script that registers and starts the runners of `request` in a `guest`. It holds the registration token: send it
/// over standard input, never as an argument.
///
/// It is only the forge's part. A runtime puts what it needs before it: the Docker scripts of
/// [`container`](crate::container) and [`container::cache_prefix`](crate::container::cache_prefix), or in a VM those of
/// [`vm`](crate::vm). It also refuses a
/// route whose runner stays outside the guest, which no script registers.
///
/// # Errors
/// [`BootstrapError::MissingJitConfig`] for a runner of a GitHub scale set that got none.
/// What GitLab cannot do: [`BootstrapError::StrictGitLabShares`] and [`BootstrapError::MissingRunnerToken`]. What Azure
/// DevOps and Bitbucket cannot: [`BootstrapError::StrictAzureShares`], [`BootstrapError::StrictBitbucket`] and
/// [`BootstrapError::MissingBitbucketBundle`].
/// [`BootstrapError::SandboxedRelayRunner`] for a Gitea or GitLab job from Kinhin Relay in a sandbox.
/// [`BootstrapError::SharedBuildkiteJob`] for several Buildkite agents with the token of one job.
/// [`BootstrapError::NotPorted`] for what no guest with Windows can do: Bitbucket and `isolation: strict` in a container, every
/// forge but GitHub in a VM. [`BootstrapError::WindowsGuestShares`] for several runners in one.
/// [`BootstrapError::NotPorted`] for the host itself, which has no script, see
/// [`host_registration`](crate::host_registration).
pub fn registration_script(
    request: &RegistrationRequest<'_>,
    guest: RegistrationGuest,
) -> Result<Secret<String>, BootstrapError> {
    let forge = request.forge.credentials().forge;
    let in_guest = match guest {
        RegistrationGuest::LinuxContainer => Guest::Container,
        RegistrationGuest::TartVm => Guest::Vm,
        RegistrationGuest::WindowsContainer | RegistrationGuest::HyperVVm => {
            return windows::registration_script(request, guest).map(Secret::new);
        }
        RegistrationGuest::Host => return Err(BootstrapError::NotPorted { forge, guest }),
    };
    let script = match forge {
        ForgeId::Gitea | ForgeId::Forgejo => gitea::registration_script(request, in_guest),
        // A scale set registers its runners itself, and hands out what they start with.
        ForgeId::GitHub if request.forge.registration() == ForgeRegistration::JitConfig => {
            github::jit::registration_script(request, in_guest)?
        }
        ForgeId::KinhinRelay => relay::registration_script(request, in_guest)?,
        ForgeId::GitHub => github::registration_script(request, in_guest),
        ForgeId::GitLab => gitlab::registration_script(request, in_guest)?,
        ForgeId::Buildkite => buildkite::registration_script(request, in_guest)?,
        ForgeId::AzureDevOps => azure::registration_script(request, in_guest)?,
        ForgeId::Bitbucket => bitbucket::registration_script(request, in_guest)?,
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
