//! Every region runs, but only when the unit test and tests/half.rs are taken together.

pub fn half_of<T: Into<u32>>(value: Option<T>) -> Option<u32> {
    let value = value?.into();
    if value > 3 {
        return Some(3);
    }
    Some(value)
}

#[cfg(test)]
mod tests {
    use super::half_of;

    #[test]
    fn keeps_a_small_value() {
        assert_eq!(half_of(Some(1_u8)), Some(1));
    }
}
