//! Which script registers a forge's runners in a guest.

use kinhin_domain::{ForgeId, RegistrationGuest, RegistrationRequest, Secret};

use crate::{BootstrapError, gitea};

/// The script that registers and starts the runners of `request` in a `guest`. It holds the registration token: send it
/// over standard input, never as an argument.
///
/// It is only the forge's part. A runtime puts what it needs before it: the Docker scripts of
/// [`container`](crate::container) and [`container::cache_prefix`](crate::container::cache_prefix). It also refuses a
/// route whose runner stays outside the guest, which no script registers.
///
/// # Errors
/// [`BootstrapError::NotPorted`] for a forge or a guest that has no script here: the host itself never has one, see
/// [`host_registration`](crate::host_registration).
pub fn registration_script(
    request: &RegistrationRequest<'_>,
    guest: RegistrationGuest,
) -> Result<Secret<String>, BootstrapError> {
    let forge = request.forge.credentials().forge;
    match (forge, guest) {
        (ForgeId::Gitea | ForgeId::Forgejo, RegistrationGuest::LinuxContainer) => {
            Ok(Secret::new(gitea::container_registration_script(request)))
        }
        (ForgeId::Gitea | ForgeId::Forgejo, RegistrationGuest::TartVm | RegistrationGuest::Host)
        | (ForgeId::GitHub | ForgeId::GitLab | ForgeId::Buildkite | ForgeId::AzureDevOps | ForgeId::Bitbucket, _) => {
            Err(BootstrapError::NotPorted { forge, guest })
        }
    }
}
