//! The mounts of this machine, from `/proc/self/mountinfo`.

/// One mount.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Mount {
    /// Where it is.
    pub point: String,
    /// What kind of file system, such as `fuse.fuse2fs`.
    pub kind: String,
    /// What is mounted.
    pub source: String,
}

/// The mounts, the last one last. A line reads `id parent major:minor root point options [optional…] - type source
/// options`; one that does not is left out.
#[must_use]
pub fn parse(text: &str) -> Vec<Mount> {
    let read = |line: &str| {
        // A space inside of a field is escaped, so this ` - ` is the separator.
        let (before, after) = line.split_once(" - ")?;
        let (kind, rest) = after.split_once(' ')?;
        Some(Mount {
            point: unescaped(before.split(' ').nth(4)?),
            kind: unescaped(kind),
            source: unescaped(rest.split(' ').next().unwrap_or_default()),
        })
    };
    text.lines().filter_map(read).collect()
}

/// The kernel writes a space, a tab, a newline and a backslash as `\` and three octal digits.
fn unescaped(field: &str) -> String {
    let mut parts = field.split('\\');
    let mut bytes = parts.next().unwrap_or_default().as_bytes().to_vec();
    for part in parts {
        let digits = part.get(..3);
        let code = digits.and_then(|digits| u8::from_str_radix(digits, 8).ok());
        if let Some((code, rest)) = code.zip(part.get(3..)) {
            bytes.push(code);
            bytes.extend(rest.as_bytes());
        } else {
            bytes.push(b'\\');
            bytes.extend(part.as_bytes());
        }
    }
    String::from_utf8_lossy(&bytes).into_owned()
}
