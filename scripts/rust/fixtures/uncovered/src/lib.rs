//! Every line of `parse` runs, but not the error side of its `?`. Nothing calls the other two.

pub fn parse(text: &str) -> Result<u32, std::num::ParseIntError> {
    let value = text.parse::<u32>()?;
    Ok(value)
}

pub fn never_called() -> u32 {
    7
}

#[cfg(not(coverage))]
pub fn hidden_from_coverage() -> u32 {
    8
}

#[cfg(test)]
mod tests {
    #[test]
    fn parses_a_number() {
        assert_eq!(super::parse("7"), Ok(7));
    }
}
