//! Values that must not be printed.

use std::fmt;

/// A credential, or a script that holds one. It has no `Display`, and its `Debug` form says nothing about the content,
/// so it cannot reach a log or an error message by accident.
///
/// Making one does not register it with the log redactor: that lives in `kinhin-core`, which has to register every
/// secret it loads or mints.
///
/// ```compile_fail,E0277
/// println!("{}", kinhin_domain::Secret::new("token"));
/// ```
#[derive(Clone, PartialEq, Eq)]
pub struct Secret<T>(T);

impl<T> Secret<T> {
    /// Wraps a secret value.
    pub const fn new(value: T) -> Self {
        Self(value)
    }

    /// The value, for the one place that has to send it.
    pub const fn expose(&self) -> &T {
        &self.0
    }
}

impl<T> fmt::Debug for Secret<T> {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.write_str("Secret([REDACTED])")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn debug_output_never_holds_the_value() {
        let secret = Secret::new("ghp_token".to_owned());
        assert_eq!(format!("{:?}", Some(&secret)), "Some(Secret([REDACTED]))");
        assert_eq!(secret.expose(), "ghp_token");
    }
}
