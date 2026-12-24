//! Structs that mirror a mapping with known keys.

/// Declares a struct whose fields are the optional keys of a mapping.
macro_rules! record {
    ($(#[$meta:meta])* struct $name:ident { $($(#[$field_meta:meta])* $field:ident: $type:ty = $key:literal,)+ }) => {
        $(#[$meta])*
        #[derive(Debug, Default)]
        pub(crate) struct $name {
            $($(#[$field_meta])* pub(crate) $field: Option<$type>,)+
        }

        impl $crate::yaml::Decode for $name {
            fn decode(
                node: &$crate::yaml::Node,
                path: &$crate::yaml::Path,
            ) -> Result<Self, $crate::yaml::DecodeError> {
                let fields = $crate::yaml::Fields::of(node, path)?;
                Ok(Self { $($field: fields.optional($key)?,)+ })
            }
        }

        #[cfg(test)]
        impl $crate::written::HasKeys for $name {
            const KEYS: &'static [&'static str] = &[$($key),+];
        }
    };
}
