//! Checks that many keys share.

use std::fmt::Display;
use std::ops::RangeInclusive;

use kinhin_domain::IsolationMode;

use crate::error::{ConfigError, Result};
use crate::suggestion;

/// `value`, which has to be `least` or more when it is there. `note` ends the error.
pub(crate) fn at_least(value: Option<i64>, least: i64, key: &str, note: &str) -> Result<Option<i64>> {
    if value.is_some_and(|value| value < least) {
        invalid!("{key} must be >= {least}{note}");
    }
    Ok(value)
}

/// `value`, which has to be in `range` when it is there. `unit` follows the range in the error, with its own space.
pub(crate) fn within(value: Option<i64>, range: &RangeInclusive<i64>, key: &str, unit: &str) -> Result<Option<i64>> {
    if let Some(value) = value
        && !range.contains(&value)
    {
        let (least, most) = (range.start(), range.end());
        invalid!("{key} must be between {least} and {most}{unit}, got {value}");
    }
    Ok(value)
}

/// `values` added up, which may be more than a config number holds.
pub(crate) fn total(values: impl IntoIterator<Item = i64>) -> i128 {
    values.into_iter().map(i128::from).sum()
}

/// The path of a script, which may not be blank.
pub(crate) fn script(raw: Option<&str>, key: &str) -> Result<Option<String>> {
    if raw.is_some_and(|raw| raw.trim().is_empty()) {
        invalid!("{key} must not be empty (remove the key or point it at a script file)");
    }
    Ok(raw.map(str::to_owned))
}

/// An enum whose cases have a fixed spelling in the file.
pub(crate) trait Choice: Copy + 'static {
    /// Every case, in the order they are listed in errors.
    const CASES: &'static [(Self, &'static str)];
}

/// Declares an enum with the spelling of each case in the file.
macro_rules! choice {
    ($(#[$meta:meta])* pub enum $name:ident { $($(#[$case_meta:meta])* $case:ident = $raw:literal,)+ }) => {
        $(#[$meta])*
        #[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
        pub enum $name {
            $($(#[$case_meta])* $case,)+
        }

        impl $crate::value::Choice for $name {
            const CASES: &'static [(Self, &'static str)] = &[$((Self::$case, $raw)),+];
        }

        impl $name {
            /// The spelling in the file.
            #[must_use]
            pub const fn as_str(self) -> &'static str {
                match self { $(Self::$case => $raw,)+ }
            }
        }
    };
}

/// The case spelled `raw`.
pub(crate) fn find<T: Choice>(raw: &str) -> Option<T> {
    T::CASES.iter().find(|(_, name)| *name == raw).map(|(case, _)| *case)
}

/// The case spelled `raw`, or an error that says what `key` must be: `expected` in words.
pub(crate) fn choose<T: Choice>(raw: &str, key: &str, expected: &str) -> Result<T> {
    find(raw).ok_or_else(|| ConfigError::Invalid(format!("{key} must be {expected}, got '{raw}'")))
}

/// The case spelled `raw`, or an error that lists every spelling.
pub(crate) fn choose_listed<T: Choice>(raw: &str, key: &str) -> Result<T> {
    let names: Vec<&str> = T::CASES.iter().map(|(_, name)| *name).collect();
    choose(raw, key, &format!("one of {}", names.join(", ")))
}

/// An `isolation:` value, in any case. `None` when the key is absent.
pub(crate) fn isolation(raw: Option<&str>, key: &str) -> Result<Option<IsolationMode>> {
    let Some(raw) = raw else { return Ok(None) };
    let mode = IsolationMode::from_raw(&raw.to_lowercase());
    let known = || IsolationMode::ALL.iter().map(|mode| mode.as_str());
    mode.map_or_else(|| Err(unknown_name(raw, key, known())), |mode| Ok(Some(mode)))
}

/// The error for a value that is none of `known`, with a suggestion when one is close.
pub(crate) fn unknown_name(raw: &str, key: &str, known: impl Iterator<Item = &'static str>) -> ConfigError {
    let known: Vec<&str> = known.collect();
    let hint = suggestion::hint(raw, known.iter().copied());
    let list = known.join(", ");
    ConfigError::Invalid(format!("{key} must be one of {list}, got '{raw}'{hint}"))
}

/// `values` in a sentence: `a, b, c`.
pub(crate) fn listed<T: Display>(values: impl IntoIterator<Item = T>) -> String {
    let values: Vec<String> = values.into_iter().map(|value| value.to_string()).collect();
    values.join(", ")
}

/// A number in an error, with a fraction even when it is whole: `2.0`.
pub(crate) fn double(value: f64) -> String {
    format!("{value:?}").to_lowercase()
}
