//! The YAML 1.1 values a scalar can stand for, as Yams (the Swift loader's YAML library) reads them.

use super::node::Scalar;

/// `true`, `yes` or `on` and their opposites, in any case, unless quoted.
pub(crate) fn boolean(scalar: &Scalar) -> Option<bool> {
    if scalar.is_text() {
        return None;
    }
    match scalar.text.to_lowercase().as_str() {
        "true" | "yes" | "on" => Some(true),
        "false" | "no" | "off" => Some(false),
        _ => None,
    }
}

/// A decimal, `0x`, `0b`, `0o` or `0` (octal) integer, or a base 60 one (`1:30`), unless quoted. `_` is ignored.
pub(crate) fn integer(scalar: &Scalar) -> Option<i64> {
    if !scalar.is_plain() {
        return None;
    }
    let text = scalar.text.replace('_', "");
    if text == "0" {
        return Some(0);
    }
    let sign = if text.starts_with('-') { "-" } else { "" };
    let digits = text.strip_prefix(['-', '+']).unwrap_or(&text);
    for (prefix, radix) in [("0x", 16), ("0b", 2), ("0o", 8), ("0", 8)] {
        if let Some(rest) = digits.strip_prefix(prefix) {
            return i64::from_str_radix(&format!("{sign}{rest}"), radix).ok();
        }
    }
    if digits.contains(':') {
        let magnitude = digits.split(':').try_fold(0_i64, |total, part| {
            total.checked_mul(60)?.checked_add(part.parse::<i64>().ok()?)
        })?;
        return if sign.is_empty() {
            Some(magnitude)
        } else {
            magnitude.checked_neg()
        };
    }
    text.parse().ok()
}

/// A number with or without a fraction, `.inf`, `.nan`, or a base 60 one (`1:30.5`), unless quoted. `_` is ignored.
pub(crate) fn double(scalar: &Scalar) -> Option<f64> {
    if !scalar.is_plain() {
        return None;
    }
    match scalar.text.to_lowercase().as_str() {
        ".inf" | "+.inf" => return Some(f64::INFINITY),
        "-.inf" => return Some(f64::NEG_INFINITY),
        ".nan" => return Some(f64::NAN),
        _ => {}
    }
    let text = scalar.text.replace('_', "");
    if !text.contains(':') {
        return text.parse().ok();
    }
    let digits = text.strip_prefix(['-', '+']).unwrap_or(&text);
    let magnitude = digits
        .split(':')
        .try_fold(0.0_f64, |total, part| Some(total.mul_add(60.0, part.parse().ok()?)))?;
    Some(if text.starts_with('-') { -magnitude } else { magnitude })
}

#[cfg(test)]
mod tests {
    use super::super::node::Form;
    use super::*;

    fn scalar(text: &str, form: Form) -> Scalar {
        Scalar {
            text: text.to_owned(),
            form,
        }
    }

    fn plain(text: &str) -> Scalar {
        scalar(text, Form::Plain)
    }

    #[test]
    fn booleans_are_yaml_1_1_words() {
        for (text, expected) in [
            ("true", Some(true)),
            ("YES", Some(true)),
            ("on", Some(true)),
            ("False", Some(false)),
            ("no", Some(false)),
            ("OFF", Some(false)),
            ("y", None),
            ("1", None),
            ("", None),
        ] {
            assert_eq!(boolean(&plain(text)), expected, "{text}");
        }
        assert_eq!(boolean(&scalar("true", Form::Quoted)), None);
        assert_eq!(boolean(&scalar("true", Form::PlainText)), None);
        assert_eq!(boolean(&scalar("true", Form::Tagged { plain: false })), Some(true));
    }

    #[test]
    fn integers_are_yaml_1_1_numbers() {
        for (text, expected) in [
            ("0", Some(0)),
            ("12", Some(12)),
            ("+12", Some(12)),
            ("-12", Some(-12)),
            ("1_000", Some(1000)),
            ("0x1F", Some(31)),
            ("-0x10", Some(-16)),
            ("0b101", Some(5)),
            ("0o12", Some(10)),
            ("012", Some(10)),
            ("08", None),
            // Yams reads neither.
            ("+0", None),
            ("-0", None),
            ("1:30", Some(90)),
            ("-1:30", Some(-90)),
            ("1:x", None),
            ("9223372036854775807:0", None),
            ("1:9223372036854775807", None),
            ("9223372036854775807", Some(i64::MAX)),
            ("9223372036854775808", None),
            ("1.0", None),
            ("1e3", None),
            ("", None),
            (" 1", None),
        ] {
            assert_eq!(integer(&plain(text)), expected, "{text}");
        }
        assert_eq!(integer(&scalar("1", Form::Quoted)), None);
        assert_eq!(integer(&scalar("1", Form::PlainText)), Some(1));
        assert_eq!(integer(&scalar("1", Form::Tagged { plain: true })), Some(1));
    }

    #[test]
    fn doubles_are_yaml_1_1_numbers() {
        for (text, expected) in [
            ("0.5", Some(0.5)),
            ("1", Some(1.0)),
            ("-1_0.5", Some(-10.5)),
            ("1e3", Some(1000.0)),
            (".5", Some(0.5)),
            (".INF", Some(f64::INFINITY)),
            ("+.inf", Some(f64::INFINITY)),
            ("-.inf", Some(f64::NEG_INFINITY)),
            ("1:30.5", Some(90.5)),
            ("-1:30", Some(-90.0)),
            ("1:x", None),
            ("half", None),
            ("", None),
        ] {
            assert_eq!(double(&plain(text)), expected, "{text}");
        }
        assert!(double(&plain(".NaN")).is_some_and(f64::is_nan));
        assert_eq!(double(&scalar("0.5", Form::Quoted)), None);
    }
}
