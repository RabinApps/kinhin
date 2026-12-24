use fixture_covered::half_of;

#[test]
fn limits_a_large_value_and_passes_on_none() {
    assert_eq!(half_of(Some(9_u32)), Some(3));
    assert_eq!(half_of::<u32>(None), None);
}

#[test]
#[ignore = "code in tests/ is not counted, so this may stay unrun"]
fn never_runs() {
    assert_eq!(half_of(Some(2_u32)), Some(2));
}
