//! What looks after a runner outside its guest on Linux and on a Mac: the helper of an instance, what starts and ends that,
//! and the folders and sockets that it uses. What holds the runner in is a [`linux`](crate::linux) matter.

pub mod bytes;
pub mod command;
pub mod control;
pub mod fifo;
pub mod helper;
pub mod host;
pub mod links;
pub mod runner;
pub mod running;
pub mod shares;
pub mod sockets;
