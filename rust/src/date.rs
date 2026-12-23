//! Minimal calendar arithmetic on `YYYY-MM-DD` strings. Pure: the current
//! date is always passed in by the caller.

use crate::api::model::DateError;

/// Days since 1970-01-01 (proleptic Gregorian calendar).
pub type DayNumber = i64;

/// Parses `YYYY-MM-DD` and rejects impossible dates such as `2026-02-30`.
pub fn parse(input: &str) -> Result<DayNumber, DateError> {
    let err = || DateError {
        input: input.to_owned(),
    };
    let bytes = input.as_bytes();
    if bytes.len() != 10 || bytes[4] != b'-' || bytes[7] != b'-' {
        return Err(err());
    }
    let num = |range: std::ops::Range<usize>| -> Result<i64, DateError> {
        let part = &input[range];
        if !part.bytes().all(|b| b.is_ascii_digit()) {
            return Err(err());
        }
        part.parse().map_err(|_| err())
    };
    let (year, month, day) = (num(0..4)?, num(5..7)?, num(8..10)?);
    if !(1..=12).contains(&month) || day < 1 || day > days_in_month(year, month) {
        return Err(err());
    }
    Ok(days_from_civil(year, month, day))
}

/// Formats a day number as `YYYY-MM-DD`.
pub fn format(day: DayNumber) -> String {
    let (y, m, d) = civil_from_days(day);
    format!("{y:04}-{m:02}-{d:02}")
}

/// Day number of the Monday on or before `day`.
pub fn monday_of(day: DayNumber) -> DayNumber {
    // 1970-01-01 was a Thursday: (day + 3) mod 7 is 0 on Mondays.
    day - (day + 3).rem_euclid(7)
}

fn is_leap(year: i64) -> bool {
    (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
}

fn days_in_month(year: i64, month: i64) -> i64 {
    match month {
        1 | 3 | 5 | 7 | 8 | 10 | 12 => 31,
        4 | 6 | 9 | 11 => 30,
        2 if is_leap(year) => 29,
        _ => 28,
    }
}

// Howard Hinnant's algorithms (http://howardhinnant.github.io/date_algorithms.html).
fn days_from_civil(y: i64, m: i64, d: i64) -> DayNumber {
    let y = if m <= 2 { y - 1 } else { y };
    let era = y.div_euclid(400);
    let yoe = y - era * 400;
    let mp = (m + 9) % 12;
    let doy = (153 * mp + 2) / 5 + d - 1;
    let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy;
    era * 146_097 + doe - 719_468
}

fn civil_from_days(z: DayNumber) -> (i64, i64, i64) {
    let z = z + 719_468;
    let era = z.div_euclid(146_097);
    let doe = z - era * 146_097;
    let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    let y = yoe + era * 400 + i64::from(m <= 2);
    (y, m, d)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn epoch_and_round_trip() {
        assert_eq!(parse("1970-01-01"), Ok(0));
        for s in ["2026-12-23", "2024-02-29", "2000-03-01", "1999-12-31"] {
            assert_eq!(format(parse(s).unwrap()), s);
        }
    }

    #[test]
    fn crosses_month_and_year() {
        assert_eq!(
            parse("2027-01-01").unwrap() - parse("2026-12-31").unwrap(),
            1
        );
        assert_eq!(
            parse("2024-03-01").unwrap() - parse("2024-02-28").unwrap(),
            2
        );
        assert_eq!(
            parse("2026-03-01").unwrap() - parse("2026-02-28").unwrap(),
            1
        );
    }

    #[test]
    fn rejects_bad_input() {
        for s in [
            "",
            "2026-1-01",
            "2026/01/01",
            "2026-13-01",
            "2026-02-29",
            "2026-04-31",
            "abcd-ef-gh",
            "2026-00-10",
            "2026-01-00",
            "+026-01-01",
        ] {
            assert!(parse(s).is_err(), "{s} should be rejected");
        }
    }

    #[test]
    fn monday_of_week() {
        // 2026-12-23 is a Wednesday.
        let wed = parse("2026-12-23").unwrap();
        assert_eq!(format(monday_of(wed)), "2026-12-21");
        assert_eq!(
            monday_of(parse("2026-12-21").unwrap()),
            parse("2026-12-21").unwrap()
        );
        assert_eq!(
            format(monday_of(parse("2027-01-03").unwrap())),
            "2026-12-28"
        );
    }
}
