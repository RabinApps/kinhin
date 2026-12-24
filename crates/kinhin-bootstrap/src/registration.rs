//! Which script registers a forge's runners in a guest.

use kinhin_domain::{ForgeId, ForgeRegistration, RegistrationGuest, RegistrationRequest, Secret};

use crate::{BootstrapError, gitea, github};

/// The script that registers and starts the runners of `request` in a `guest`. It holds the registration token: send it
/// over standard input, never as an argument.
///
/// It is only the forge's part. A runtime puts what it needs before it: the Docker scripts of
/// [`container`](crate::container) and [`container::cache_prefix`](crate::container::cache_prefix). It also refuses a
/// route whose runner stays outside the guest, which no script registers.
///
/// # Errors [`BootstrapError::NotPorted`] for a forge or a guest that has no script here, and for a scale set of
/// GitHub: the host itself never has one, see [`host_registration`](crate::host_registration).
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
            if request.forge.registration() != ForgeRegistration::JitConfig =>
        {
            github::container_registration_script(request)
        }
        _ => return Err(BootstrapError::NotPorted { forge, guest }),
    };
    Ok(Secret::new(script))
}
