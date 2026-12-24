//! Windows has no transport yet: whether it will be a named pipe or a Unix socket is an open decision
//! (`docs/plans/rust-flutter/decision-log.md`), and the app has to be able to use it too.

use std::future::{Ready, ready};
use std::path::Path;
use std::sync::Arc;

use kinhin_core::os::Os;

use super::{Listen, Stream};
use crate::Error;

pub(super) fn bind(_os: Arc<dyn Os>, _path: &Path) -> Ready<Result<Box<dyn Listen>, Error>> {
    ready(Err(Error::NoTransport))
}

pub(super) fn connect(_path: &Path) -> Ready<Result<Box<dyn Stream>, Error>> {
    ready(Err(Error::NoTransport))
}
