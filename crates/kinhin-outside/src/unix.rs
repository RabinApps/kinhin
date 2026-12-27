//! What looks after a runner outside its guest on Linux and on a Mac: the helper of an instance, what starts and ends that,
//! and the folders and sockets that it uses. What holds the runner in, and makes its disk, comes as a
//! [`Keeping`](cage::Keeping).

pub mod bytes;
pub mod cage;
pub mod command;
pub mod control;
pub(crate) mod empty;
pub mod fifo;
pub mod helper;
pub mod here;
pub mod host;
pub mod links;
pub mod machine;
pub mod processes;
pub mod runner;
pub mod running;
pub mod shares;
pub mod sockets;
