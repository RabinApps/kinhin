//! A config without its secrets: the text, the values, and the way back.

use std::collections::BTreeMap;

use kinhin_config::{Document, RestoreError, Restored, Secrets, Shown};
use serde::Deserialize;
use serde_json::{Value, json};

use super::corpus::files;

const MASK: &str = "[REDACTED]";

/// `hunter2` is a secret everywhere, all text is one under some keys, and so is the path of the address in a `url`.
struct Rules;

impl Secrets for Rules {
    fn announces(&self, before: &str) -> bool {
        ["password: ", "token: ", "--token "]
            .iter()
            .any(|end| before.ends_with(end))
    }

    fn cut(&self, text: &str, before: &str, is_address: bool) -> String {
        if before == "authorization: " && text.starts_with("bearer ") {
            return format!("bearer {MASK}");
        }
        match text.rsplit_once('/').filter(|_| is_address) {
            Some((host, _)) => format!("{host}/{MASK}"),
            None => text.replace("hunter2", MASK),
        }
    }
}

struct NoSecrets;

impl Secrets for NoSecrets {
    fn announces(&self, _: &str) -> bool {
        false
    }

    fn cut(&self, text: &str, _: &str, _: bool) -> String {
        text.to_owned()
    }
}

fn shown(text: &str) -> Shown {
    Document::read(text).unwrap().shown(&Rules)
}

/// `text` without its secrets, as text and as JSON.
fn both(text: &str) -> (String, Value) {
    let shown = shown(text);
    (shown.text().to_owned(), shown.read().unwrap())
}

#[test]
fn a_file_without_secrets_is_shown_as_it_is() {
    let own = [
        "",
        "# only a comment",
        "\u{feff}a: 1\r\nb: |2\r\n   x\r\n\r\n# c\r\nc: > # d\r\n  y\r\n",
        "{a: , b: [x, &c y, *c]}\n",
        "a: &x [1, 'b''c', \"d\\\n  e\"] # é\n? [k]\n: *x\n--- \nb",
    ];
    for text in own {
        let document = Document::read(text).unwrap();
        assert_eq!(document.shown(&NoSecrets).text(), text);
    }
    for (name, text) in files("valid") {
        for text in [text.replace('\n', "\r\n"), text] {
            let document = Document::read(&text).unwrap();
            assert_eq!(document.shown(&NoSecrets).text(), text, "{name}");
        }
    }
    assert!(Document::read("a: [").is_err());
    let scalars = "a: \"\\u0062\" # c\n";
    let document = Document::read(scalars).unwrap();
    assert_eq!(document.scalars().collect::<Vec<_>>(), ["a", "b"]);
}

#[test]
fn each_value_is_cut_where_it_ends() {
    for (text, expected, values) in [
        // Whatever is under such a key is a secret, with all of its words, however it is written.
        (
            "password: a b, c # d",
            "password: [REDACTED] # d",
            json!({"password": MASK}),
        ),
        ("password: 'it''s'", "password: '[REDACTED]'", json!({"password": MASK})),
        (
            "password: !!str &a x",
            "password: !!str &a [REDACTED]",
            json!({"password": MASK}),
        ),
        ("password: 12", "password: [REDACTED]", json!({"password": MASK})),
        (
            "password: |\n  a\n  b\n\nc: 1",
            "password: |\n  [REDACTED]\n\nc: 1",
            json!({"password": MASK, "c": 1}),
        ),
        (
            "password: >-\n  a\n  b",
            "password: >-\n  [REDACTED]",
            json!({"password": MASK}),
        ),
        ("password: a\n  b", "password: [REDACTED]", json!({"password": MASK})),
        (
            "password: [a, {b: c}]",
            "password: [[REDACTED], {b: [REDACTED]}]",
            json!({"password": [MASK, {"b": MASK}]}),
        ),
        // Nothing is no secret.
        ("password: ~", "password: ~", json!({"password": null})),
        ("password: ''", "password: ''", json!({"password": ""})),
        ("password:", "password:", json!({"password": null})),
        // The key of a key is not that of its value, and `{` is no value.
        (
            "token: {keychain: x}",
            "token: {keychain: [REDACTED]}",
            json!({"token": {"keychain": MASK}}),
        ),
        (
            "run: [a, --token, b, c]",
            "run: [a, --token, [REDACTED], c]",
            json!({"run": ["a", "--token", MASK, "c"]}),
        ),
        (
            "run: [[--token], b]",
            "run: [[--token], b]",
            json!({"run": [["--token"], "b"]}),
        ),
        (
            "authorization: bearer x",
            "authorization: bearer [REDACTED]",
            json!({"authorization": "bearer [REDACTED]"}),
        ),
        // Only the part of a value that is one, in its quotes and on its line.
        ("a: x hunter2 y", "a: x [REDACTED] y", json!({"a": "x [REDACTED] y"})),
        (
            "a: \"\\u0068unter2 y\"",
            "a: \"[REDACTED] y\"",
            json!({"a": "[REDACTED] y"}),
        ),
        ("a: 'it''s hunter2'", "a: [REDACTED]", json!({"a": MASK})),
        ("a: x\n  hunter2", "a: [REDACTED]", json!({"a": MASK})),
        (
            "a: |\r\n  x\r\n\r\n    hunter2 y\r\nb: 1\r\n",
            "a: |\r\n  x\r\n\r\n    [REDACTED] y\r\nb: 1\r\n",
            json!({"a": "x\n\n  [REDACTED] y\n", "b": 1}),
        ),
        // An address, also in a list and through an alias.
        (
            "base_URL: https://h/x",
            "base_URL: https://h/[REDACTED]",
            json!({"base_URL": "https://h/[REDACTED]"}),
        ),
        ("url: [h/x]", "url: [h/[REDACTED]]", json!({"url": ["h/[REDACTED]"]})),
        (
            "x: &x h/x\nurl: *x",
            "x: &x h/[REDACTED]\nurl: *x",
            json!({"x": "h/[REDACTED]", "url": "h/[REDACTED]"}),
        ),
        (
            "x: &x h\ny: &y [*x]\npassword: *y",
            "x: &x [REDACTED]\ny: &y [*x]\npassword: *y",
            json!({"x": MASK, "y": [MASK], "password": [MASK]}),
        ),
        // Keys, also two that look the same then.
        ("hunter2 a: 1", "[REDACTED] a: 1", json!({"[REDACTED] a": 1})),
        ("a: 1 # hunter2", "a: 1 # [REDACTED]", json!({"a": 1})),
        ("a: &hunter2 1", "a: &[REDACTED] 1", json!({"a": 1})),
    ] {
        assert_eq!(both(text), (expected.to_owned(), values), "{text}");
    }
    let twice = "'hunter2': 1\n\"\\u0068unter2\": 2\n";
    assert_eq!(both(twice).1, json!({"[REDACTED]": 2}));
}

#[test]
fn a_private_key_is_cut_to_its_end() {
    let begin = "-----BEGIN RSA PRIVATE KEY-----";
    let lines = format!("a: 1\n# {begin}\n# abc\n# -----END RSA PRIVATE KEY-----\nb: 2\n");
    let expected = format!("a: 1\n# {begin}\n# {MASK}\n# {MASK}\nb: 2\n");
    assert_eq!(both(&lines), (expected, json!({"a": 1, "b": 2})));
    let list = format!("a: ['{begin}', abc, '-----END x', d]");
    assert_eq!(both(&list).1, json!({"a": [begin, MASK, MASK, "d"]}));
    let whole = format!("a: '{begin} abc -----END x'\nb: 1\n");
    assert_eq!(both(&whole).0, whole);
    let certificate = "a: '-----BEGIN CERTIFICATE'\nb: 1\n";
    assert_eq!(both(certificate).0, certificate);
}

#[derive(Debug, Deserialize, PartialEq)]
struct Typed {
    text: Option<String>,
    whole: Option<i64>,
    number: Option<f64>,
    any: Option<Value>,
    texts: Option<BTreeMap<String, String>>,
}

/// Looks at the value before it knows what it wants.
#[derive(Debug, Deserialize, PartialEq)]
#[serde(untagged)]
enum Either {
    Section { size: i64 },
    Flag(bool),
}

#[test]
fn the_type_of_a_key_decides_how_a_scalar_is_read() {
    let typed = |text: &str| shown(text).read::<Typed>();
    let nothing = || typed("{}").unwrap();
    for (text, expected) in [
        (
            "text: 1.10",
            Typed {
                text: Some("1.10".to_owned()),
                ..nothing()
            },
        ),
        ("text: ~", nothing()),
        (
            "whole: 012",
            Typed {
                whole: Some(10),
                ..nothing()
            },
        ),
        (
            "number: 1:30.5",
            Typed {
                number: Some(90.5),
                ..nothing()
            },
        ),
        (
            "any: 1.10",
            Typed {
                any: Some(json!("1.10")),
                ..nothing()
            },
        ),
        (
            "any: 012",
            Typed {
                any: Some(json!("012")),
                ..nothing()
            },
        ),
        (
            "any: 1.5",
            Typed {
                any: Some(json!(1.5)),
                ..nothing()
            },
        ),
        (
            "any: .inf",
            Typed {
                any: Some(json!(".inf")),
                ..nothing()
            },
        ),
        (
            "any: [True, FALSE, yes, 'true', !!int 1, x]",
            Typed {
                any: Some(json!([true, false, "yes", "true", "1", "x"])),
                ..nothing()
            },
        ),
        // What `<<` merges in counts less than what is there, and an alias is what it names.
        (
            "x-a: &a {text: a, whole: 1}\n<<: *a\nwhole: 2\ntexts: {a: 1, [b]: c}\nunknown: [1]",
            Typed {
                text: Some("a".to_owned()),
                whole: Some(2),
                texts: Some(BTreeMap::from([("a".to_owned(), "1".to_owned())])),
                ..nothing()
            },
        ),
    ] {
        assert_eq!(typed(text), Some(expected), "{text}");
    }
    for text in [
        "whole: x",
        "whole: [1]",
        "number: x",
        "text: [a]",
        "[a]",
        "",
        "whole: hunter2",
    ] {
        assert_eq!(typed(text), None, "{text}");
    }
    assert_eq!(shown("&a [*a]").read::<Value>(), Some(json!([[]])));

    // Such a type gets the number once the text did not fit.
    assert_eq!(shown("size: 1_000").read(), Some(Either::Section { size: 1000 }));
    assert_eq!(shown("true").read(), Some(Either::Flag(true)));
}

const HOOKS: &str = "\
# ours: hunter2
hooks:
  # hunter2 is old
  - name: a
    url: https://h/one
  - {name: b, url: 'https://h/two'} # b
plain:
  - https://h/x hunter2 # c
  - password: |
      three
      four
hunter2 key: {password: 5}
";

/// What `change` makes of the text that is shown of `old`, with its secrets.
fn restore(old: &str, change: impl Fn(&str) -> String) -> Result<String, RestoreError> {
    let old = shown(old);
    let new = change(old.text());
    let restored = old.restore(&new)?;
    let now = shown(restored.text());
    assert!(restored.is_hidden_in(&old, &now), "{}", restored.text());
    assert_eq!(restored.readable().len(), new.len());
    assert_eq!(Restored::with_masks(restored.readable()), new);
    Ok(restored.text().to_owned())
}

/// The same with one piece of the text replaced by another one.
fn replaced(old: &str, from: &str, to: &str) -> Result<String, RestoreError> {
    restore(old, |shown| {
        assert!(shown.contains(from), "{from} is not in {shown}");
        shown.replacen(from, to, 1)
    })
}

#[test]
fn a_mask_that_stays_where_it_was_becomes_the_secret_again() {
    assert_eq!(restore(HOOKS, str::to_owned).unwrap(), HOOKS);
    for (from, to) in [
        // Around it anything can change: order, layout, the comments and the other keys.
        ("    url: https", "    format: slack\n    url: https"),
        ("# b", "# also b\nnew: 1"),
        (
            "  - name: a\n",
            "  - name: new\n    url: https://h/typed\n  - name: a\n",
        ),
        ("plain:", "\"plain\":"),
        ("name: b, ", "events: [x], name: b, "),
    ] {
        assert_eq!(replaced(HOOKS, from, to).unwrap(), HOOKS.replacen(from, to, 1), "{to}");
    }
    let shown = shown(HOOKS).text().to_owned();
    let (head, hooks) = shown.split_once("  - name: a").unwrap();
    let (a, rest) = hooks.split_once("  - {").unwrap();
    let (b, rest) = rest.split_once('\n').unwrap();
    let swapped = restore(HOOKS, |_| format!("{head}  - {{{b}\n  - name: a{a}{rest}")).unwrap();
    assert!(swapped.contains("{name: b, url: 'https://h/two'}") && swapped.contains("name: a\n    url: https://h/one"));
    // What is gone is gone, and what was typed is what counts.
    let removed = restore(HOOKS, |_| format!("{head}  - name: a{a}")).unwrap();
    assert!(removed.contains("https://h/one") && !removed.contains("two"));
    let typed = replaced(HOOKS, "https://h/[REDACTED]", "https://i/mine").unwrap();
    assert!(typed.contains("https://i/mine") && !typed.contains("https://h/one"));
    // An anchor that nothing names shares nothing.
    assert_eq!(replaced("url: h/1", "url: ", "url: &u ").unwrap(), "url: &u h/1");
    // One that was there before is no secret.
    assert_eq!(
        replaced("a: 'x [REDACTED]'", "a: ", "b: 1\na: ").unwrap(),
        "b: 1\na: 'x [REDACTED]'"
    );
}

const LISTS: &str = "a:\n  - {url: h/1}\n  - {url: h/2}\nb: {url: h/3}\nc: d\n";
const NAMES: &str = "a:\n  - {name: x, url: h/1}\n  - {name: x, url: h/2}\n  - {pattern: y, url: h/3}\n";
const KEYS: &str = "x: {hunter2: 1, \"\\u0068unter2\": 2, a: 3}\n";
const SHARED: &str = "a: &a {url: h/1}\nb: 1\n";
const COMMENTS: &str = "a: 1 # hunter2\nb:\n  c: 1 # hunter2 x\n  d: 1 # hunter2 x\n";

/// Tries changes that would put a secret elsewhere: the old text, what is replaced in it, by what, and the reason.
fn all_refused(cases: &[(&str, &str, &str, &str)]) {
    for (old, from, to, expected) in cases {
        let error = replaced(old, from, to).unwrap_err().to_string();
        assert!(error.contains(expected), "{to}: {error}");
        assert!(!error.contains("hunter2") && !error.contains("_REDACTED_"), "{error}");
    }
}

#[test]
fn a_mask_in_another_place_is_refused() {
    all_refused(&[
        // A key that is no text has no name, not the empty one.
        ("'': {url: h/1}", "'': ", "'': 1\n? [a]\n: ", "?: there is no hidden"),
        ("? [hunter2]\n: 1", ": 1", ": 2", "?: there is no hidden"),
        // Under another key, in another entry, or in a new one.
        (
            HOOKS,
            "    url: https",
            "    name2: https",
            "hooks.a.name2: there is no hidden",
        ),
        (HOOKS, "name: a", "name: c", "hooks.c: there is no hidden"),
        (
            HOOKS,
            "name: a\n",
            "name: a\n    copy: https://h/[REDACTED]\n",
            "hooks.a.copy: there is no hidden",
        ),
        (
            HOOKS,
            "plain:",
            "labels: ['https://h/[REDACTED]']\nplain:",
            "labels: there is no hidden",
        ),
        (
            HOOKS,
            "[REDACTED] key",
            "a [REDACTED] key",
            "a [REDACTED] key: there is no hidden",
        ),
        (HOOKS, "[REDACTED] key", "key", "key: there is no hidden"),
        (HOOKS, "hooks:\n", "hooks2:\n", "hooks2: there is no hidden"),
        (HOOKS, "name: b", "name: a", "hooks.a: there is no hidden"),
        (
            LISTS,
            "b: {url: h/[REDACTED]}",
            "b: [{url: h/[REDACTED]}]",
            "b: there is no hidden",
        ),
        (LISTS, "c: d", "c: {url: h/[REDACTED]}", "c: there is no hidden"),
    ]);
}

#[test]
fn a_mask_in_a_changed_value_is_refused() {
    all_refused(&[
        (HOOKS, "https://h/", "https://evil/", "hooks.a.url: this was changed"),
        (
            HOOKS,
            "'https://h/[REDACTED]'",
            "\"https://h/[REDACTED]\"",
            "hooks.b.url: this was changed",
        ),
        (
            HOOKS,
            "https://h/[REDACTED]",
            "[REDACTED]",
            "hooks.a.url: this was changed",
        ),
        (
            HOOKS,
            "[REDACTED] key:",
            "'[REDACTED] key':",
            "[REDACTED] key: this was changed",
        ),
    ]);
}

#[test]
fn a_mask_that_could_be_of_several_places_is_refused() {
    all_refused(&[
        // Nothing says which one it is.
        (NAMES, "x, url", "x, b: 1, url", "a.x: there is no hidden"),
        (KEYS, "a: 3", "a: 4", "x.[REDACTED]: there is no hidden"),
        (
            LISTS,
            "  - {url: h/[REDACTED]}\n",
            "",
            "a: a value in this list is hidden",
        ),
        (
            LISTS,
            "  - {url: h/[REDACTED]}\n",
            "  - {url: h/[REDACTED], b: 1}\n",
            "a: a value in this list is hidden",
        ),
        (
            LISTS,
            "  - {url: h/[REDACTED]}\n",
            "  - [url, h/[REDACTED]]\n",
            "a: a value in this list is hidden",
        ),
        ("a: [&b x, *b, hunter2]", "x", "x", "a: a value in this list is hidden"),
        ("a: [[b], hunter2]", "[b]", "[c]", "a: a value in this list is hidden"),
        // An alias would copy it, and an anchor or a tag has no place for it.
        (
            SHARED,
            "b: 1",
            "b: *a",
            "h/[REDACTED]: a hidden value cannot be kept where an anchor",
        ),
        ("a: 1\nurl: h/1\n", "a: 1", "a: &[REDACTED] 1", "the name of an anchor"),
    ]);
}

#[test]
fn a_mask_in_another_comment_or_document_is_refused() {
    all_refused(&[
        // A comment stays a comment, that one, and there.
        (HOOKS, "# ours", "# mine", "the comment '# mine: [REDACTED]'"),
        (
            HOOKS,
            "plain:",
            "# ours: [REDACTED]\nplain:",
            "the comment '# ours: [REDACTED]'",
        ),
        (
            HOOKS,
            "name: a",
            "name: a # ours: [REDACTED]",
            "the comment '# ours: [REDACTED]'",
        ),
        (HOOKS, "# ours", "ours", "ours: there is no hidden"),
        (COMMENTS, "c: 1", "c: 2", "the comment '# [REDACTED] x'"),
        // The document as a whole.
        (HOOKS, "plain:", "---\nplain:", "config: there is no hidden"),
        ("a: hunter2", "a: ", "- ", "config: there is no hidden"),
        (HOOKS, "hooks:\n", "hooks: [\n", "config is not valid YAML"),
        (
            HOOKS,
            "[REDACTED] key: {password: [REDACTED]}",
            "[REDACTED]: 1\n[REDACTED] : [",
            "config is not valid YAML",
        ),
    ]);
    // Two documents do not become one.
    let several = restore("a: hunter2\n---\nb: 1\n", |_| "b: 1\n".to_owned());
    assert_eq!(several.unwrap(), "b: 1\n");
}

#[test]
fn a_secret_that_would_be_shown_or_read_differently_is_noticed() {
    let old = shown("a: |\n  hunter2\n  x\nb: 1\n");
    // With less room in front, the second line of it is no longer a part of it.
    let restored = old.restore("a: |2\n   [REDACTED]\n  x\nb: 1\n");
    assert!(restored.is_err());
    let restored = old.restore(&old.text().replace("a: |", "a: >")).unwrap();
    assert!(!restored.is_hidden_in(&old, &shown(restored.text())));
    let restored = old.restore(old.text()).unwrap();
    let open = Document::read(restored.text()).unwrap().shown(&NoSecrets);
    assert!(!restored.is_hidden_in(&old, &open));
    assert!(!restored.is_hidden_in(&old, &shown("")));
}
