//! The name of the processor, in what each system says about it.

/// The first `model name` of `/proc/cpuinfo`. Empty when it has none.
#[cfg(any(target_os = "linux", test))]
pub(super) fn in_cpuinfo(text: &str) -> String {
    let mut lines = text.lines().filter(|line| line.starts_with("model name"));
    let name = lines.next().and_then(|line| line.split_once(':'));
    name.map(|(_, name)| name.trim().to_owned()).unwrap_or_default()
}

/// The text of a registry value, which is written as `[REG_SZ] "text"`.
#[cfg(any(windows, test))]
pub(super) fn in_registry(value: &str) -> String {
    value.split('"').nth(1).unwrap_or_default().trim().to_owned()
}

pub(super) fn or_unknown(name: &str) -> String {
    if name.is_empty() { "unknown" } else { name }.to_owned()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_name_is_what_the_system_calls_the_processor() {
        let two = "processor\t: 0\nmodel name\t: AMD Ryzen 9: the first \nmodel name\t: other\n";
        assert_eq!(in_cpuinfo(two), "AMD Ryzen 9: the first");
        assert_eq!(in_cpuinfo("processor\t: 0\nmodel name\n"), "");
        assert_eq!(
            in_registry("[REG_SZ] \"Intel(R) Core(TM) i7  \""),
            "Intel(R) Core(TM) i7"
        );
        assert_eq!(in_registry(""), "");
        assert_eq!(or_unknown("x"), "x");
        assert_eq!(or_unknown(""), "unknown");
    }
}
