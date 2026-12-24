//! Everything that is wrong with a config file, in the order it was found.

use std::collections::BTreeSet;
use std::fmt::Debug;

use crate::error::{ConfigError, Result};

/// What is wrong with a config file.
#[derive(Debug, Default)]
pub(crate) struct Findings(Vec<Finding>);

#[derive(Debug)]
struct Finding {
    /// What it is recognized by in another version of the file. It can quote secrets, so nobody may see it.
    mark: String,
    error: ConfigError,
}

impl Findings {
    /// Notes `text`, which says all there is to say about it.
    pub(crate) fn add(&mut self, text: String) {
        self.add_marked(text.clone(), ConfigError::Invalid(text));
    }

    /// Notes `error`, which is recognized by `mark`.
    pub(crate) fn add_marked(&mut self, mark: String, error: ConfigError) {
        self.0.push(Finding { mark, error });
    }

    /// What `result` has, or else its default, with the error noted.
    ///
    /// Reading stops at the first error, so there can be more wrong with what it was made from, `source`. Only as long as
    /// that stays as it is, the error stands for the same problems.
    pub(crate) fn keep<T: Default>(&mut self, source: &dyn Debug, result: Result<T>) -> T {
        match result {
            Ok(value) => value,
            Err(error) => {
                self.add_marked(format!("{error}\n{source:?}"), error);
                T::default()
            }
        }
    }

    /// The first thing that is wrong.
    pub(crate) fn into_first(self) -> Option<ConfigError> {
        self.into_first_besides(&Self::default())
    }

    /// The first thing that is wrong and is not among `known`.
    pub(crate) fn into_first_besides(self, known: &Self) -> Option<ConfigError> {
        let known: BTreeSet<&str> = known.0.iter().map(|finding| finding.mark.as_str()).collect();
        let mut findings = self.0.into_iter();
        let first = findings.find(|finding| !known.contains(finding.mark.as_str()));
        first.map(|finding| finding.error)
    }
}
