//! User-space kernels for strict containers. Ported from `ContainerSandbox.swift`.

/// A user-space kernel a strict Docker container runs under (`docker.runtime_sandbox`). Its system calls go to that
/// kernel, not to the host's, so a kernel bug that a job reaches is one in the sandbox.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ContainerSandbox {
    /// gVisor: the `runsc` runtime, registered with the Docker daemon.
    GVisor,
}

impl ContainerSandbox {
    /// Its name in the configuration.
    #[must_use]
    pub const fn name(self) -> &'static str {
        match self {
            Self::GVisor => "gvisor",
        }
    }

    /// The name of its binary, and of the Docker runtime passed to `--runtime`.
    #[must_use]
    pub const fn runtime_name(self) -> &'static str {
        match self {
            Self::GVisor => "runsc",
        }
    }

    /// Where its binary may be when neither the trusted directories nor `PATH` have it.
    pub(crate) const fn extra_directory(self) -> &'static str {
        match self {
            Self::GVisor => "/opt/gvisor",
        }
    }
}
