//! Config values that YAML may write in more than one way.

use serde::{Deserialize, Serialize};

/// Any scalar, for a key that takes text: `name: 123` is the name `123`.
#[derive(Clone, Debug, Deserialize, PartialEq, Serialize)]
#[serde(untagged)]
pub enum Scalar {
    /// `true` or `false`.
    Bool(bool),
    /// A whole number.
    Integer(i64),
    /// Any other number.
    Number(f64),
    /// Text.
    Text(String),
}

/// A Boolean key's value. YAML's `yes`, `no`, `on` and `off` arrive as text, and so does a value that is not a Boolean
/// at all, which the config loader rejects.
#[derive(Clone, Debug, Deserialize, Eq, PartialEq, Serialize)]
#[serde(untagged)]
pub enum Toggle {
    /// `true` or `false`.
    Bool(bool),
    /// Text.
    Text(String),
}

#[cfg(test)]
mod tests {
    use serde_json::{from_value, json, to_value};

    use super::*;

    #[test]
    fn a_scalar_keeps_the_kind_it_was_written_with() {
        for (json, scalar) in [
            (json!(true), Scalar::Bool(true)),
            (json!(123), Scalar::Integer(123)),
            (json!(1.5), Scalar::Number(1.5)),
            (json!("123"), Scalar::Text("123".to_owned())),
        ] {
            assert_eq!(from_value::<Scalar>(json.clone()).unwrap(), scalar);
            assert_eq!(to_value(&scalar).unwrap(), json);
        }
        assert!(from_value::<Scalar>(json!(["a"])).is_err());
    }

    #[test]
    fn a_toggle_takes_booleans_and_text_only() {
        assert_eq!(from_value::<Toggle>(json!(false)).unwrap(), Toggle::Bool(false));
        assert_eq!(
            from_value::<Toggle>(json!("on")).unwrap(),
            Toggle::Text("on".to_owned())
        );
        assert!(from_value::<Toggle>(json!(1)).is_err());
    }
}
