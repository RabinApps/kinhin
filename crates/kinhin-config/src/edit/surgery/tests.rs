use super::*;

/// `accounts.0.scope` as steps.
fn steps(path: &str) -> Vec<Step<'_>> {
    let step = |part| str::parse(part).map_or(Step::Key(part), Step::Item);
    path.split('.').filter(|part| !part.is_empty()).map(step).collect()
}

fn edit(text: &str, change: impl FnOnce(&mut Document) -> Result<(), EditError>) -> Result<String, String> {
    let mut document = Document::read(text).unwrap();
    let result = change(&mut document).map_err(|error| error.to_string());
    let after = document.into_text();
    if result.is_err() {
        assert_eq!(after, text);
    }
    result.map(|()| after)
}

fn plain(text: &str) -> Value {
    Value::Plain(text.to_owned())
}

fn list(items: &[&str]) -> Value {
    Value::List(items.iter().map(|item| Value::Word((*item).to_owned())).collect())
}

fn map(entries: &[(&str, Value)]) -> Value {
    Value::Map(
        entries
            .iter()
            .map(|(name, value)| ((*name).to_owned(), value.clone()))
            .collect(),
    )
}

fn check_set(cases: &[(&str, &str, Value, &str)]) {
    for (text, place, value, expected) in cases {
        let result = edit(text, |document| document.set(&steps(place), value));
        assert_eq!(result.as_deref(), Ok(*expected), "{text}");
        let windows = edit(&text.replace('\n', "\r\n"), |document| {
            document.set(&steps(place), value)
        });
        // Without a line break in the file there is none to follow.
        if text.contains('\n') {
            assert_eq!(windows, Ok(expected.replace('\n', "\r\n")), "{text}");
        }
    }
}

const REFUSED: &str = " is written in a way that cannot be edited here without changing something else; edit \
                       config.yaml directly";

#[test]
fn a_value_is_replaced_in_place() {
    check_set(&[
        ("a:   1   # why\nb: 2\n", "a", plain("5"), "a:   5   # why\nb: 2\n"),
        ("a: # why\nb: 2\n", "a", plain("5"), "a: 5 # why\nb: 2\n"),
        ("a:\n  5\n", "a", plain("6"), "a: 6\n"),
        ("a: !!int 5\n", "a", plain("6"), "a: 6\n"),
        ("a: &x 5\n", "a", plain("6"), "a: 6\n"),
        ("a: |\n  text\n  more\n\nb: 1\n", "a", plain("6"), "a: 6\n\nb: 1\n"),
        ("n: &n 1\na: *n\n", "a", plain("6"), "n: &n 1\na: 6\n"),
        ("a: # why\n  - x\n  - y\nb: 1", "a", plain("6"), "a: 6 # why\nb: 1"),
        ("{a: 1, b: 2}\n", "a", plain("6"), "{a: 6, b: 2}\n"),
        ("{a: , b: 2}\n", "a", map(&[("c", plain("6"))]), "{a: {c: 6} , b: 2}\n"),
        (
            "a:\n  b: 1 # x\n  'c' : 2\n",
            "a.c",
            plain("6"),
            "a:\n  b: 1 # x\n  'c' : 6\n",
        ),
        ("a: 1 # x\n", "a", map(&[("c", plain("6"))]), "a: # x\n  c: 6\n"),
        ("a:\n  - x\n", "a", map(&[("c", plain("6"))]), "a:\n  c: 6\n"),
        (
            "\u{feff}é: 'ü' # ö\nb: 1\n",
            "b",
            plain("6"),
            "\u{feff}é: 'ü' # ö\nb: 6\n",
        ),
        ("a: 05\n", "a", plain("5"), "a: 05\n"),
    ]);
}

#[test]
fn a_new_entry_goes_where_it_belongs() {
    check_set(&[
        // To the end of the file, whose own end stays as it is.
        ("a: 1\n# end\n\n", "b", plain("6"), "a: 1\n# end\nb: 6\n\n"),
        ("a: 1", "b", plain("6"), "a: 1\nb: 6"),
        ("\u{feff}a: 1\n", "b", plain("6"), "\u{feff}a: 1\nb: 6\n"),
        ("a: 1\n", "b.c", plain("6"), "a: 1\nb:\n  c: 6\n"),
        // To the top of a section.
        (
            "a: # x\n    # y\n    b: 1\n",
            "a.c",
            plain("6"),
            "a: # x\n    c: 6\n    # y\n    b: 1\n",
        ),
        // Behind the last entry when it has lines of its own, and for an item of a list.
        (
            "a:\n  b: 1 # x\n\nc: 1\n",
            "a.d.e",
            plain("6"),
            "a:\n  b: 1 # x\n  d:\n    e: 6\n\nc: 1\n",
        ),
        (
            "a:\n- b: 1\n  c: 2 # x\n- d\n",
            "a.0.e",
            plain("6"),
            "a:\n- b: 1\n  c: 2 # x\n  e: 6\n- d\n",
        ),
        // In place of nothing.
        ("a: # x\nb: 1\n", "a.c", plain("6"), "a: # x\n  c: 6\nb: 1\n"),
        (
            "a: {} # x\nb: 1\n",
            "a.c.d",
            plain("6"),
            "a: # x\n  c:\n    d: 6\nb: 1\n",
        ),
        ("a: ~\n", "a.c", plain("6"), "a:\n  c: 6\n"),
        ("a: {b: {}}\n", "a.b.c", plain("6"), "a: {b: {c: 6}}\n"),
        ("a: {b: 1,}\n", "a.c", plain("6"), "a: {b: 1, c: 6,}\n"),
        // Over what a merge brings in elsewhere.
        (
            "x: &x {b: 1}\na:\n  <<: *x\n",
            "a.c",
            plain("6"),
            "x: &x {b: 1}\na:\n  c: 6\n  <<: *x\n",
        ),
    ]);
}

#[test]
fn a_list_keeps_the_items_it_has() {
    let text = "a: # x\n  # one\n  - 'b' # b\n  # two\n  - c # c\n";
    check_set(&[
        (text, "a", list(&["b", "c"]), text),
        (
            text,
            "a",
            list(&["b", "c", "d"]),
            "a: # x\n  # one\n  - 'b' # b\n  # two\n  - c # c\n  - d\n",
        ),
        (
            text,
            "a",
            list(&["c", "d"]),
            "a: # x\n  # one\n  # two\n  - c # c\n  - d\n",
        ),
        (text, "a", list(&["d"]), "a: # x\n  # one\n  # two\n  - d\n"),
        ("a: [b, c]\n", "a", list(&["b", "d"]), "a: [b, d]\n"),
        ("a: [b, c]\n", "a", list(&["c", "b"]), "a: [c, b]\n"),
        ("a: [b, c]\n", "a", list(&[]), "a: []\n"),
        ("a: []\n", "a", list(&["b"]), "a: [b]\n"),
        ("a:\n- b\n- c\n", "a", list(&["b", "d", "c"]), "a: [b, d, c]\n"),
    ]);
    // The comments say something about an order that is gone.
    let result = edit(text, |document| document.set(&steps("a"), &list(&["c", "b"])));
    assert_eq!(result, Err(format!("a{REFUSED}")));
}

#[test]
fn a_mapping_keeps_the_entries_it_has() {
    let value = map(&[("b", plain("1")), ("e", plain("6"))]);
    check_set(&[
        (
            "a:\n  b: 1 # b\n  c: 2 # c\n  # x\n",
            "a",
            value.clone(),
            "a:\n  e: 6\n  b: 1 # b\n  # x\n",
        ),
        ("a: {c: 2, b: 0}\n", "a", value, "a: {b: 1, e: 6}\n"),
    ]);
}

#[test]
fn an_item_is_added_at_the_end() {
    let item = map(&[("b", plain("6")), ("c", map(&[("d", plain("7"))]))]);
    for (text, place, expected) in [
        (
            "a:\n  - b: 1 # x\n\nc: 1\n",
            "a",
            "a:\n  - b: 1 # x\n  - b: 6\n    c:\n      d: 7\n\nc: 1\n",
        ),
        ("a:\n- &x b\n", "a", "a:\n- &x b\n- b: 6\n  c:\n    d: 7\n"),
        ("a: [b]\n", "a", "a: [b, {b: 6, c: {d: 7}}]\n"),
        ("a: []\n", "a", "a:\n  - b: 6\n    c:\n      d: 7\n"),
        ("z: 1\n", "a", "z: 1\na:\n  - b: 6\n    c:\n      d: 7\n"),
        ("z: 1\n", "a.b", "z: 1\na:\n  b:\n    - b: 6\n      c:\n        d: 7\n"),
        (
            "a:\n  - - b\n",
            "a.0",
            "a:\n  - - b\n    - b: 6\n      c:\n        d: 7\n",
        ),
    ] {
        let result = edit(text, |document| document.push(&steps(place), &item));
        assert_eq!(result.as_deref(), Ok(expected), "{text}");
    }
    for text in ["a: 1\n", "a: {b: 1}\n", "a:\n- &x-y b\n", "l: &l [b]\na: *l\n"] {
        let result = edit(text, |document| document.push(&steps("a"), &item));
        assert_eq!(result, Err(format!("a{REFUSED}")), "{text}");
    }
}

#[test]
fn what_is_removed_takes_its_lines_with_it() {
    for (text, place, expected) in [
        ("a: 1 # a\nb: 2\n", "a", "b: 2\n"),
        ("a: 1\nb: 2 # b\n", "b", "a: 1\n"),
        ("a: 1\r\nb: 2", "b", "a: 1"),
        (
            "a: 1\n\n# c\nb:\n  c: 1\n  # d\n  e: 2\n# f\n",
            "b",
            "a: 1\n\n# c\n# f\n",
        ),
        (
            "a: # x\n  # y\n  b: 1\n  # z\nc: 1\n",
            "a.b",
            "a: {} # x\n  # y\n  # z\nc: 1\n",
        ),
        ("a:\n  - b: 1\n", "a.0", "a: []\n"),
        ("a:\n  - b: 1\n    c: 2\n  - d\n", "a.0", "a:\n  - d\n"),
        ("a:\n  - b: 1\n    c: 2\n  - d\n", "a.1", "a:\n  - b: 1\n    c: 2\n"),
        ("a:\n  - b: 1\n    c: 2\n", "a.0.b", "a:\n  - c: 2\n"),
        ("a:\n  - b: 1\n    c: 2\n", "a.0.c", "a:\n  - b: 1\n"),
        ("a: {b: 1, c: 2}\n", "a.b", "a: {c: 2}\n"),
        ("a: {b: 1, c: 2}\n", "a.c", "a: {b: 1}\n"),
        ("a: {b: 1}\n", "a.b", "a: {}\n"),
        ("a: [b]\n", "a.0", "a: []\n"),
        ("a: 1\n", "b", "a: 1\n"),
        ("a: 1\n", "b.c", "a: 1\n"),
        ("a: ~\n", "a.c", "a: ~\n"),
    ] {
        let result = edit(text, |document| document.remove(&steps(place)));
        assert_eq!(result.as_deref(), Ok(expected), "{text}");
    }
    for (text, place) in [
        // It is the whole document.
        ("a: 1\n", "a"),
        ("a: 1\n", ""),
        // An alias elsewhere needs it, or would mean something else.
        ("a: &x 1\nb: *x\n", "a"),
        ("a: &x 1\nb: &x 2\nc: *x\n", "b"),
        // It comes from elsewhere.
        ("x: &x {b: 1}\na:\n  <<: *x\n", "a.b"),
        ("x: &x {b: 1}\na: *x\n", "a.b"),
        // A comment of the next key.
        ("a:\n  - b: 1\n    # c\n    c: 2\n", "a.0.b"),
        ("a:\n  - b: 1\n", "a.0.b"),
        ("a:\n  - - b\n", "a.0.0"),
        ("a:\n  -\n    - b\n", "a.0.0"),
        ("a: [1]\n", "a.1"),
        ("a: 1\n", "a.0"),
        ("a: [1]\n", "a.b"),
    ] {
        let result = edit(text, |document| document.remove(&steps(place)));
        assert!(result.is_err_and(|error| error.ends_with(REFUSED)), "{text}");
    }
}

#[test]
fn a_key_is_renamed_where_it_is() {
    let rename = |text, place, name| edit(text, |document| document.rename(&steps(place), name));
    assert_eq!(
        rename("a:\n  b: 1 # x\n", "a.b", "c-1").as_deref(),
        Ok("a:\n  c-1: 1 # x\n")
    );
    assert_eq!(
        rename("a:\n  'b': 1\n", "a.b", "c d").as_deref(),
        Ok("a:\n  \"c d\": 1\n")
    );
    for (text, place) in [
        ("a: 1\nc: 1\n", "a"),
        ("a: 1\n", "b"),
        ("a: [1]\n", "a.0"),
        ("a: 1\n", ""),
    ] {
        assert_eq!(
            rename(text, place, "c"),
            Err(format!("{}{REFUSED}", shown(place))),
            "{text}"
        );
    }
}

fn shown(place: &str) -> String {
    place.replace(".0", "[0]")
}

#[test]
fn what_would_change_something_else_is_refused() {
    for (text, place) in [
        // The anchor would lead elsewhere, or nowhere.
        ("a: &x 1\nb: *x\n", "a"),
        ("a: &x {b: 1}\nc: *x\n", "a.b"),
        ("a: &x {b: 1}\nc: *x\n", "c.b"),
        ("x: &x {b: {c: 1}}\na:\n  <<: *x\n", "a.b"),
        ("a: | # x\n  text\n", "a"),
        ("a: b\n", "a.b"),
        ("a: [b]\n", "a.b"),
        ("a:\n  ? [b]\n  : 1\n", "a.c"),
        ("a: |+\n  text\n\n", "b"),
        ("a: 1\n...\n", "b"),
        ("{}\n", "a"),
        ("{a}\n", "a"),
        ("a: [b]\n", "a.0"),
        ("a: 1\n", ""),
    ] {
        let result = edit(text, |document| document.set(&steps(place), &plain("6")));
        assert_eq!(result, Err(format!("{}{REFUSED}", shown(place))), "{text}");
    }
}

#[test]
fn a_part_that_cannot_be_edited_refuses_the_whole() {
    let more = edit("a: &a [b]\nc: *a\n", |document| {
        document.set(&steps("a"), &list(&["b", "d"]))
    });
    assert_eq!(more, Err(format!("a{REFUSED}")));
    let other = edit("a: &a {b: 1}\nc: *a\n", |document| {
        document.set(&steps("a"), &map(&[("b", plain("6"))]))
    });
    assert_eq!(other, Err(format!("a.b{REFUSED}")));
    let push = edit("a: 1\n", |document| document.push(&steps("a.b"), &plain("6")));
    assert_eq!(push, Err(format!("a.b{REFUSED}")));
    let rename = edit("a: 1\n", |document| document.rename(&steps("a.b"), "c"));
    assert_eq!(rename, Err(format!("a.b{REFUSED}")));
}

#[test]
fn a_document_is_a_mapping() {
    for (text, expected) in [
        ("", "config is not valid YAML — top level must be a mapping"),
        ("[a]", "config is not valid YAML — top level must be a mapping"),
        (
            "a: 1\na: 2\n",
            "config is not valid YAML — the key 'a' is there twice in one mapping",
        ),
    ] {
        assert_eq!(Document::read(text).unwrap_err().to_string(), expected);
    }
}

#[test]
fn nested_aliases_do_not_take_forever() {
    let line = |level: usize| {
        format!(
            "l{level}: &l{level} [{}*l{}]\n",
            "*l0, ".repeat(9).replace("l0", &format!("l{}", level - 1)),
            level - 1
        )
    };
    let bomb = "l0: &l0 [x]\n".to_owned() + &(1..60).map(line).collect::<String>();
    let result = edit(&bomb, |document| document.set(&steps("z"), &plain("6")));
    assert_eq!(result, Ok(bomb + "z: 6\n"));
}

#[test]
fn a_document_can_be_asked() {
    let document = Document::read("x: &x {b: 1}\na:\n  <<: *x\n  c: 2\n").unwrap();
    let text = |keys: &[&str]| document.get(keys).and_then(|node| node.text().map(str::to_owned));
    assert_eq!(text(&["a", "b"]).as_deref(), Some("1"));
    assert_eq!(text(&["a", "c"]).as_deref(), Some("2"));
    assert_eq!(text(&["a", "c", "d"]), None);
    assert_eq!(text(&["d"]), None);
}
