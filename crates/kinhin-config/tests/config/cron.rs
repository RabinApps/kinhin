//! Cron expressions.

use kinhin_config::CronExpression;

fn cron(text: &str) -> CronExpression {
    CronExpression::parse(text).unwrap()
}

/// The days of the first week of March 2026 it names. It starts on a Sunday, so that a day is its weekday and one.
fn days(text: &str) -> Vec<i64> {
    let expression = cron(text);
    (1..=7).filter(|day| expression.matches_day(3, *day, day - 1)).collect()
}

// Swift: CronExpressionTests.testParsesLiteralListRangeAndStepFields, testStarWithStepAndStartWithStep.
#[test]
fn times_are_lists_ranges_and_steps() {
    let expression = cron(" 0,30  9-17/4\t1-5 jan,MAR mon-fri ");
    assert_eq!(expression.source(), "0,30  9-17/4\t1-5 jan,MAR mon-fri");
    assert_eq!(expression.minutes().collect::<Vec<_>>(), [0, 30]);
    assert_eq!(expression.hours().collect::<Vec<_>>(), [9, 13, 17]);
    for (text, minutes) in [
        ("*/15 * * * *", &[0, 15, 30, 45][..]),
        ("5/20 * * * *", &[5, 25, 45]),
        ("?/30 * * * *", &[0, 30]),
        ("7,5-6,5 * * * *", &[5, 6, 7]),
    ] {
        assert_eq!(cron(text).minutes().collect::<Vec<_>>(), minutes, "{text}");
    }
}

// Swift: CronExpressionTests.testSundayIsZeroOrSevenAndStarStopsAtSix, testWeekdayAndMonthFilters,
// testDayOfMonthAndDayOfWeekBothRestrictedMatchEither, testLeapDay.
#[test]
fn days_are_of_the_month_or_of_the_week() {
    for (text, expected) in [
        ("0 0 * * *", &[1, 2, 3, 4, 5, 6, 7][..]),
        ("0 0 * * 7", &[1]),
        ("0 0 * * 0,7", &[1]),
        ("0 0 * * sat,mon", &[2, 7]),
        ("0 0 3 * *", &[3]),
        ("0 0 3 * ?", &[3]),
        ("0 0 3 * fri", &[3, 6]),
        ("0 0 */3 * mon-thu", &[4]),
        ("0 0 * feb *", &[]),
    ] {
        assert_eq!(days(text), expected, "{text}");
    }
    assert!(cron("0 0 29 2 *").matches_day(2, 29, 4));
    // With a weekday the month's length does not matter.
    assert!(cron("0 0 31 2 mon").matches_day(2, 9, 1));
}

// Swift: CronExpressionTests.testMacros.
#[test]
fn a_macro_stands_for_an_expression() {
    for (name, fields) in [
        ("@yearly", "0 0 1 1 *"),
        ("@annually", "0 0 1 1 *"),
        ("@monthly", "0 0 1 * *"),
        ("@weekly", "0 0 * * 0"),
        ("@Daily", "0 0 * * *"),
        ("@midnight", "0 0 * * *"),
        ("@hourly", "0 * * * *"),
    ] {
        let (named, written) = (cron(name), cron(fields));
        assert_eq!(named.source(), name);
        let times = |cron: &CronExpression| (cron.minutes().collect::<Vec<_>>(), cron.hours().collect::<Vec<_>>());
        assert_eq!(times(&named), times(&written), "{name}");
        for (month, day, weekday) in [(1, 1, 4), (3, 1, 0), (3, 2, 1)] {
            let is_named = |cron: &CronExpression| cron.matches_day(month, day, weekday);
            assert_eq!(is_named(&named), is_named(&written), "{name} on {month}-{day}");
        }
    }
}

// Swift: CronExpressionTests.testRejectsMalformedExpressions.
#[test]
fn a_bad_expression_is_refused() {
    for (text, expected) in [
        ("", "'' needs 5 fields (minute hour day-of-month month day-of-week)"),
        (
            "* * * *",
            "'* * * *' needs 5 fields (minute hour day-of-month month day-of-week)",
        ),
        (
            "* * * * * *",
            "'* * * * * *' needs 5 fields (minute hour day-of-month month day-of-week)",
        ),
        (
            "@sometimes",
            "'@sometimes' needs 5 fields (minute hour day-of-month month day-of-week)",
        ),
        ("60 * * * *", "minute field '60': 60 is outside 0-59"),
        ("* 24 * * *", "hour field '24': 24 is outside 0-23"),
        ("* * 0 * *", "day-of-month field '0': 0 is outside 1-31"),
        ("* * 32 * *", "day-of-month field '32': 32 is outside 1-31"),
        ("* * * 13 *", "month field '13': 13 is outside 1-12"),
        ("* * * * 8", "day-of-week field '8': 8 is outside 0-7"),
        ("5-1 * * * *", "minute field '5-1': range 5-1 runs backwards"),
        ("*/0 * * * *", "minute field '*/0': step '0' must be a positive number"),
        ("*/x * * * *", "minute field '*/x': step 'x' must be a positive number"),
        ("*/ * * * *", "minute field '*/': step '' must be a positive number"),
        ("*/2/2 * * * *", "minute field '*/2/2': empty or malformed"),
        ("a * * * *", "minute field 'a': 'a' is not a number"),
        ("+5 * * * *", "minute field '+5': '+5' is not a number"),
        ("1-x * * * *", "minute field '1-x': 'x' is not a number"),
        ("x-1 * * * *", "minute field 'x-1': 'x' is not a number"),
        ("L * * * *", "minute field 'L': 'L' is not a number"),
        ("1,,2 * * * *", "minute field '1,,2': empty or malformed"),
        ("1-2-3 * * * *", "minute field '1-2-3': malformed range '1-2-3'"),
        ("0 0 31 2 *", "'0 0 31 2 *' never matches a real date"),
        ("0 0 31 4,6 *", "'0 0 31 4,6 *' never matches a real date"),
    ] {
        assert_eq!(CronExpression::parse(text).unwrap_err().to_string(), expected, "{text}");
    }
}
