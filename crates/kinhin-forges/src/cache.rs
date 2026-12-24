//! What is kept of the answers of a forge, so that it is asked less often.

mod absence;
mod conditional;
mod registration;
mod shared;

pub(crate) use absence::Absence;
pub(crate) use conditional::ConditionalCache;
pub(crate) use registration::RegistrationCache;
pub(crate) use shared::SharedList;
