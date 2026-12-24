//! The loader that a program names, such as `/lib64/ld-linux-x86-64.so.2`. The kernel opens it for execution too, so the
//! runner must be allowed to run it.

use std::io::{Read, Seek, SeekFrom};

/// A program header that names the loader.
const INTERPRETER: u64 = 3;
/// The size of a 64-bit program header.
const ENTRY: usize = 56;

/// The loader of `program`: a 64-bit little-endian ELF file, which is what x86-64 and arm64 Linux run. `None` for
/// anything else, a script included.
pub fn interpreter(program: &mut (impl Read + Seek)) -> Option<String> {
    let header = read(program, 0, 64)?;
    if !header.starts_with(&[0x7F, b'E', b'L', b'F', 2, 1]) {
        return None;
    }
    let (table, size, count) = (number(&header, 32, 8), number(&header, 54, 2), number(&header, 56, 2));
    // A sound file has a handful. The product cannot overflow: both numbers have 16 bits.
    let entries = (0..count.min(255)).map(|index| table.saturating_add(index * size));
    let mut entries = entries.map_while(|offset| read(program, offset, ENTRY));
    let entry = entries.find(|entry| number(entry, 0, 4) == INTERPRETER)?;
    let length = usize::try_from(number(&entry, 32, 8)).ok();
    let length = length.filter(|length| (2..=4096).contains(length))?;
    let name = read(program, number(&entry, 8, 8), length)?;
    let name = name.split(|byte| *byte == 0).next().unwrap_or_default();
    let name = std::str::from_utf8(name).ok();
    name.filter(|name| name.starts_with('/')).map(str::to_owned)
}

fn read(file: &mut (impl Read + Seek), offset: u64, length: usize) -> Option<Vec<u8>> {
    let mut bytes = vec![0; length];
    let found = file
        .seek(SeekFrom::Start(offset))
        .and_then(|_| file.read_exact(&mut bytes));
    found.ok().map(|()| bytes)
}

fn number(bytes: &[u8], offset: usize, size: usize) -> u64 {
    let digits = bytes.iter().skip(offset).take(size).rev();
    digits.fold(0, |number, digit| number << 8 | u64::from(*digit))
}
