//! Numbers in sentences.

use std::fmt::Display;

/// `count` with the word for it, such as "1 instance" or "2 instances".
#[must_use]
pub fn counted<N: Copy + Display + PartialEq + From<u8>>(count: N, one: &str, many: &str) -> String {
    let word = if count == N::from(1) { one } else { many };
    format!("{count} {word}")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_one_is_singular() {
        assert_eq!(counted(0_usize, "job", "jobs"), "0 jobs");
        assert_eq!(counted(1_u32, "job", "jobs"), "1 job");
        assert_eq!(counted(2_i64, "fix needs", "fixes need"), "2 fixes need");
    }
}
