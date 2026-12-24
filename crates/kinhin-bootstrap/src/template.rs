//! Filling values into a script file.

/// `template` with each `{{name}}` replaced by its value, and without the line break that ends the file. Values are not
/// searched for names, so one that holds `{{token}}` stays as it is. An unknown name also stays, which the comparison
/// with the golden scripts catches.
///
/// A value from outside must already be a quoted word.
pub(crate) fn render(template: &str, values: &[(&str, &str)]) -> String {
    let mut script = String::with_capacity(template.len());
    let mut rest = template.strip_suffix('\n').unwrap_or(template);
    while let Some((before, after)) = rest.split_once("{{") {
        script.push_str(before);
        let filled = after.split_once("}}").and_then(|(name, tail)| {
            let (_, value) = values.iter().find(|(known, _)| *known == name)?;
            Some((*value, tail))
        });
        let (text, tail) = filled.unwrap_or(("{{", after));
        script.push_str(text);
        rest = tail;
    }
    script.push_str(rest);
    script
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn values_are_filled_in_once() {
        let values = [("a", "{{b}}"), ("b", "2")];
        for (template, expected) in [
            ("", ""),
            ("plain\n", "plain"),
            ("two\n\n", "two\n"),
            ("{{a}} {{b}}{{b}}\n", "{{b}} 22"),
            ("{{unknown}} {{b}}", "{{unknown}} 2"),
            ("${x} {{ open {b}}", "${x} {{ open {b}}"),
        ] {
            assert_eq!(render(template, &values), expected, "{template:?}");
        }
    }
}
