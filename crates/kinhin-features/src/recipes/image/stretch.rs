//! Parts of files. An image can be larger than the memory, so that none is ever read whole. `RandomAccessFile.swift`.

use std::fs::{File, metadata};
use std::io::{self, Read, Seek, SeekFrom, Write, copy};
use std::path::Path;
use std::sync::Arc;

use sha2::{Digest, Sha256};
use tokio_util::sync::CancellationToken;

use super::RecipeImageError;
use crate::recipes::document::hexadecimal;

/// A part of a file.
#[derive(Clone, Debug)]
pub(super) struct Stretch {
    pub(super) file: Arc<Path>,
    pub(super) start: u64,
    pub(super) size: u64,
}

impl Stretch {
    /// The whole of `file`.
    pub(super) fn whole(file: &Path) -> io::Result<Self> {
        metadata(file).map(|found| Self {
            file: file.into(),
            start: 0,
            size: found.len(),
        })
    }

    /// Reads it from the start. Every read fails once `stop` is cancelled.
    pub(super) fn open(&self, stop: &CancellationToken) -> io::Result<impl Read + use<>> {
        let (size, stop) = (self.size, stop.clone());
        File::open(&self.file).and_then(|mut file| {
            file.seek(SeekFrom::Start(self.start)).map(|_| Stoppable {
                from: file.take(size),
                stop,
            })
        })
    }

    /// All of it, in memory.
    pub(super) fn read(&self, stop: &CancellationToken) -> io::Result<Vec<u8>> {
        let mut bytes = Vec::new();
        let read = self.open(stop).and_then(|mut from| from.read_to_end(&mut bytes));
        read.map(|_| bytes)
    }

    /// The lowercase hexadecimal SHA-256 of it.
    pub(super) fn sha256(&self, stop: &CancellationToken) -> io::Result<String> {
        let mut into = Hashing::new(io::sink(), u64::MAX);
        let copied = self.open(stop).and_then(|mut from| copy(&mut from, &mut into));
        copied.map(|_| into.end().2)
    }

    /// It in pieces of `size` bytes, the last one shorter.
    pub(super) fn pieces(&self, size: usize) -> impl Iterator<Item = Self> {
        let size = u64::try_from(size).unwrap_or(u64::MAX);
        let starts = (0..self.size.div_ceil(size)).map(move |number| number * size);
        starts.map(move |start| Self {
            file: Arc::clone(&self.file),
            start: self.start + start,
            size: size.min(self.size - start),
        })
    }
}

/// Reads until it is told to stop.
struct Stoppable<R> {
    from: R,
    stop: CancellationToken,
}

impl<R: Read> Read for Stoppable<R> {
    fn read(&mut self, buffer: &mut [u8]) -> io::Result<usize> {
        if self.stop.is_cancelled() {
            return Err(io::Error::other("stopped"));
        }
        self.from.read(buffer)
    }
}

/// Writes at most a number of bytes, and knows their hash.
pub(super) struct Hashing<W> {
    into: W,
    hasher: Sha256,
    /// How many bytes may still come.
    left: u64,
}

impl<W: Write> Hashing<W> {
    pub(super) fn new(into: W, limit: u64) -> Self {
        Self {
            into,
            hasher: Sha256::new(),
            left: limit,
        }
    }

    /// Where it wrote, how many bytes are missing, and the hash of all that came.
    pub(super) fn end(self) -> (W, u64, String) {
        (self.into, self.left, hexadecimal(&self.hasher.finalize()))
    }
}

impl<W: Write> Write for Hashing<W> {
    fn write(&mut self, bytes: &[u8]) -> io::Result<usize> {
        let size = u64::try_from(bytes.len()).unwrap_or(u64::MAX);
        let left = self.left.checked_sub(size).ok_or(io::ErrorKind::InvalidData)?;
        self.into.write_all(bytes)?;
        self.hasher.update(bytes);
        self.left = left;
        Ok(bytes.len())
    }

    fn flush(&mut self) -> io::Result<()> {
        self.into.flush()
    }
}

impl From<io::Error> for RecipeImageError {
    fn from(error: io::Error) -> Self {
        Self::Disk(error.to_string())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_file_is_cut_into_pieces_and_read_until_it_is_told_to_stop() {
        let folder = tempfile::tempdir().unwrap();
        let file = folder.path().join("a");
        std::fs::write(&file, [1, 2, 3]).unwrap();
        let stop = CancellationToken::new();
        let whole = Stretch::whole(&file).unwrap();
        let read: Vec<_> = whole.pieces(2).map(|piece| piece.read(&stop).unwrap()).collect();
        assert_eq!(read, [vec![1, 2], vec![3]]);
        stop.cancel();
        assert_eq!(whole.sha256(&stop).unwrap_err().to_string(), "stopped");
    }

    #[test]
    fn no_more_is_written_than_was_agreed() {
        let mut into = Hashing::new(Vec::new(), 3);
        into.write_all(b"abc").unwrap();
        into.flush().unwrap();
        assert_eq!(into.write(b"d").unwrap_err().kind(), io::ErrorKind::InvalidData);
        assert_eq!(into.into, b"abc");
        let full: &mut [u8] = &mut [];
        assert!(Hashing::new(full, 3).write(b"abc").is_err());
    }
}
