//! Cron expressions, without a clock.

use std::collections::BTreeSet;
use std::fmt;
use std::ops::RangeInclusive;

/// Five fields that say at which minutes something happens: `0 3 * * mon-fri`.
///
/// Knows lists, ranges, steps (`*/10`, `5/15`), the English names of months and weekdays, Sunday as 0 or 7 and the
/// macros such as `@daily`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct CronExpression {
    source: String,
    minutes: BTreeSet<i64>,
    hours: BTreeSet<i64>,
    days_of_month: BTreeSet<i64>,
    months: BTreeSet<i64>,
    days_of_week: BTreeSet<i64>,
    /// Both day fields name days, so that one of them is enough.
    is_either_day: bool,
}

/// Why a text is no cron expression.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum CronError {
    /// There are not five fields.
    #[error("'{0}' needs 5 fields (minute hour day-of-month month day-of-week)")]
    FieldCount(String),
    /// The day is in none of the months, such as 31 February.
    #[error("'{0}' never matches a real date")]
    NeverMatches(String),
    /// One field is wrong.
    #[error("{name} field '{field}': {problem}")]
    Field {
        /// The field.
        name: CronField,
        /// Its text.
        field: String,
        /// What is wrong with it.
        problem: CronFieldProblem,
    },
}

/// A field of a cron expression.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum CronField {
    /// The first.
    Minute,
    /// The second.
    Hour,
    /// The third.
    DayOfMonth,
    /// The fourth.
    Month,
    /// The fifth.
    DayOfWeek,
}

/// What is wrong with a field of a cron expression.
#[derive(Clone, Debug, PartialEq, Eq, thiserror::Error)]
pub enum CronFieldProblem {
    /// A number was expected.
    #[error("'{0}' is not a number")]
    NotANumber(String),
    /// The number is too small or too large.
    #[error("{value} is outside {least}-{most}")]
    OutOfRange {
        /// The number.
        value: i64,
        /// The smallest there is.
        least: i64,
        /// The largest there is.
        most: i64,
    },
    /// Something is missing, or there is more than one step.
    #[error("empty or malformed")]
    Malformed,
    /// The step is no number, or 0.
    #[error("step '{0}' must be a positive number")]
    BadStep(String),
    /// The range has more than two ends.
    #[error("malformed range '{0}'")]
    MalformedRange(String),
    /// The range ends before it starts.
    #[error("range {0} runs backwards")]
    BackwardsRange(String),
}

const MONTHS: [&str; 12] = [
    "jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec",
];
const WEEKDAYS: [&str; 7] = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"];

impl CronField {
    const fn range(self) -> RangeInclusive<i64> {
        match self {
            Self::Minute => 0..=59,
            Self::Hour => 0..=23,
            Self::DayOfMonth => 1..=31,
            Self::Month => 1..=12,
            Self::DayOfWeek => 0..=7,
        }
    }

    /// The names of its values, the first one for the least.
    const fn names(self) -> &'static [&'static str] {
        match self {
            Self::Month => &MONTHS,
            Self::DayOfWeek => &WEEKDAYS,
            Self::Minute | Self::Hour | Self::DayOfMonth => &[],
        }
    }

    fn parse(self, field: &str) -> Result<BTreeSet<i64>, CronError> {
        let mut values = BTreeSet::new();
        for part in field.split(',') {
            let part = self.parse_part(part).map_err(|problem| CronError::Field {
                name: self,
                field: field.to_owned(),
                problem,
            })?;
            values.extend(part);
        }
        Ok(values)
    }

    fn parse_part(self, part: &str) -> Result<impl Iterator<Item = i64>, CronFieldProblem> {
        let (base, step) = part
            .split_once('/')
            .map_or((part, None), |(base, step)| (base, Some(step)));
        if base.is_empty() || step.is_some_and(|step| step.contains('/')) {
            return Err(CronFieldProblem::Malformed);
        }
        let bad_step = |step: &str| CronFieldProblem::BadStep(step.to_owned());
        let step_size = step.map_or(Ok(1), |step| {
            digits(step).filter(|size| *size > 0).ok_or_else(|| bad_step(step))
        })?;
        let range = self.range();
        let (low, high) = if matches!(base, "*" | "?") {
            // 7 is only another name for Sunday.
            let is_weekday = self == Self::DayOfWeek;
            (*range.start(), if is_weekday { 6 } else { *range.end() })
        } else if let Some((low, high)) = base.split_once('-') {
            if high.contains('-') {
                return Err(CronFieldProblem::MalformedRange(base.to_owned()));
            }
            (self.number(low)?, self.number(high)?)
        } else {
            let low = self.number(base)?;
            // `5/15` goes on from 5 to the end.
            (low, if step.is_some() { *range.end() } else { low })
        };
        if low > high {
            return Err(CronFieldProblem::BackwardsRange(base.to_owned()));
        }
        Ok((low..=high).filter(move |value| (value - low) % step_size == 0))
    }

    fn number(self, text: &str) -> Result<i64, CronFieldProblem> {
        let range = self.range();
        let mut named = range.clone().zip(self.names());
        if let Some((value, _)) = named.find(|(_, name)| name.eq_ignore_ascii_case(text)) {
            return Ok(value);
        }
        let value = digits(text).ok_or_else(|| CronFieldProblem::NotANumber(text.to_owned()))?;
        if range.contains(&value) {
            Ok(value)
        } else {
            let (least, most) = (*range.start(), *range.end());
            Err(CronFieldProblem::OutOfRange { value, least, most })
        }
    }
}

/// A number without a sign.
fn digits(text: &str) -> Option<i64> {
    let is_number = text.bytes().all(|byte| byte.is_ascii_digit());
    text.parse().ok().filter(|_| is_number)
}

impl fmt::Display for CronField {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        formatter.write_str(match self {
            Self::Minute => "minute",
            Self::Hour => "hour",
            Self::DayOfMonth => "day-of-month",
            Self::Month => "month",
            Self::DayOfWeek => "day-of-week",
        })
    }
}

impl CronExpression {
    /// Reads `text`.
    ///
    /// # Errors
    /// [`CronError`] when it is no cron expression, or one that no date matches.
    pub fn parse(text: &str) -> Result<Self, CronError> {
        let source = text.trim();
        let expanded = match source.to_lowercase().as_str() {
            "@yearly" | "@annually" => "0 0 1 1 *",
            "@monthly" => "0 0 1 * *",
            "@weekly" => "0 0 * * 0",
            "@daily" | "@midnight" => "0 0 * * *",
            "@hourly" => "0 * * * *",
            _ => source,
        };
        let fields: Vec<&str> = expanded.split([' ', '\t']).filter(|field| !field.is_empty()).collect();
        let [minute, hour, day_of_month, month, day_of_week] = fields.as_slice() else {
            return Err(CronError::FieldCount(source.to_owned()));
        };
        let names_days = |field: &str| !field.starts_with(['*', '?']);
        let expression = Self {
            source: source.to_owned(),
            minutes: CronField::Minute.parse(minute)?,
            hours: CronField::Hour.parse(hour)?,
            days_of_month: CronField::DayOfMonth.parse(day_of_month)?,
            months: CronField::Month.parse(month)?,
            days_of_week: CronField::DayOfWeek
                .parse(day_of_week)?
                .into_iter()
                .map(|day| day % 7)
                .collect(),
            is_either_day: names_days(day_of_month) && names_days(day_of_week),
        };
        // Otherwise it would wait for ever.
        let has_date = |month: &i64| expression.days_of_month.iter().any(|day| *day <= longest(*month));
        if !names_days(day_of_week) && !expression.months.iter().any(has_date) {
            return Err(CronError::NeverMatches(source.to_owned()));
        }
        Ok(expression)
    }

    /// The expression as written.
    #[must_use]
    pub fn source(&self) -> &str {
        &self.source
    }

    /// The minutes of an hour it names, in order.
    pub fn minutes(&self) -> impl Iterator<Item = i64> {
        self.minutes.iter().copied()
    }

    /// The hours of a day it names, in order.
    pub fn hours(&self) -> impl Iterator<Item = i64> {
        self.hours.iter().copied()
    }

    /// Whether it names a day: a month from 1, a day of the month and a weekday, where 0 is Sunday. When it has both
    /// days of the month and weekdays, one of them is enough, as in every cron.
    #[must_use]
    pub fn matches_day(&self, month: i64, day_of_month: i64, day_of_week: i64) -> bool {
        let days = [
            self.days_of_month.contains(&day_of_month),
            self.days_of_week.contains(&day_of_week),
        ];
        self.months.contains(&month)
            && if self.is_either_day {
                days.contains(&true)
            } else {
                days == [true, true]
            }
    }
}

/// The days of a month in the year it has most.
const fn longest(month: i64) -> i64 {
    match month {
        2 => 29,
        4 | 6 | 9 | 11 => 30,
        _ => 31,
    }
}
