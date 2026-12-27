//! Body-weight trend (M4, spec 6). Pure; dates are `YYYY-MM-DD`.

use std::collections::BTreeMap;

use crate::api::model::{DateError, WeightEntry, WeightPoint, WeightTrend};
use crate::date;

/// Days in the rolling average window and the "7 hari" change.
const WEEK: i64 = 7;

/// Points with a 7-day rolling average, the latest entry and its changes.
/// Entries may come in any order; for a repeated date the later one wins.
pub fn weight_trend(entries: &[WeightEntry]) -> Result<WeightTrend, DateError> {
    let mut by_day: BTreeMap<date::DayNumber, f64> = BTreeMap::new();
    for entry in entries {
        by_day.insert(date::parse(&entry.date)?, entry.weight_kg);
    }
    let days: Vec<(date::DayNumber, f64)> = by_day.into_iter().collect();

    let average_until = |end: date::DayNumber| -> f64 {
        let window: Vec<f64> = days
            .iter()
            .filter(|(d, _)| *d > end - WEEK && *d <= end)
            .map(|(_, w)| *w)
            .collect();
        window.iter().sum::<f64>() / window.len() as f64
    };

    let points: Vec<WeightPoint> = days
        .iter()
        .map(|&(day, weight_kg)| WeightPoint {
            date: date::format(day),
            weight_kg,
            average_kg: average_until(day),
        })
        .collect();

    let Some(&(last_day, last_kg)) = days.last() else {
        return Ok(WeightTrend {
            points,
            latest: None,
            change_from_previous_kg: None,
            change_7d_kg: None,
            change_total_kg: None,
            average_7d_kg: None,
            min_kg: None,
            max_kg: None,
        });
    };
    let previous = days.len().checked_sub(2).map(|i| days[i].1);
    let week_ago = days
        .iter()
        .rev()
        .find(|(d, _)| *d <= last_day - WEEK)
        .map(|(_, w)| *w);
    let first = days[0].1;

    Ok(WeightTrend {
        latest: Some(WeightEntry {
            date: date::format(last_day),
            weight_kg: last_kg,
        }),
        change_from_previous_kg: previous.map(|p| last_kg - p),
        change_7d_kg: week_ago.map(|w| last_kg - w),
        change_total_kg: (days.len() > 1).then_some(last_kg - first),
        average_7d_kg: Some(average_until(last_day)),
        min_kg: days.iter().map(|(_, w)| *w).reduce(f64::min),
        max_kg: days.iter().map(|(_, w)| *w).reduce(f64::max),
        points,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    fn e(date: &str, weight_kg: f64) -> WeightEntry {
        WeightEntry {
            date: date.into(),
            weight_kg,
        }
    }

    fn close(a: Option<f64>, b: f64) -> bool {
        a.is_some_and(|a| (a - b).abs() < 1e-9)
    }

    #[test]
    fn empty_has_no_summary() {
        let t = weight_trend(&[]).unwrap();
        assert!(t.points.is_empty());
        assert_eq!(t.latest, None);
        assert_eq!(t.average_7d_kg, None);
    }

    #[test]
    fn single_entry_has_no_changes() {
        let t = weight_trend(&[e("2026-12-24", 72.4)]).unwrap();
        assert_eq!(t.latest, Some(e("2026-12-24", 72.4)));
        assert_eq!(t.change_from_previous_kg, None);
        assert_eq!(t.change_7d_kg, None);
        assert_eq!(t.change_total_kg, None);
        assert!(close(t.average_7d_kg, 72.4));
        assert_eq!(t.points.len(), 1);
    }

    #[test]
    fn sorts_and_keeps_the_later_entry_of_a_date() {
        let t = weight_trend(&[
            e("2026-12-24", 72.0),
            e("2026-12-20", 73.0),
            e("2026-12-24", 71.8),
        ])
        .unwrap();
        let dates: Vec<_> = t.points.iter().map(|p| p.date.as_str()).collect();
        assert_eq!(dates, ["2026-12-20", "2026-12-24"]);
        assert_eq!(t.latest, Some(e("2026-12-24", 71.8)));
        assert!(close(t.change_from_previous_kg, -1.2));
        assert!(close(t.change_total_kg, -1.2));
    }

    #[test]
    fn seven_day_change_uses_the_last_entry_a_week_older() {
        let t = weight_trend(&[
            e("2026-12-10", 75.0),
            e("2026-12-16", 74.0),
            e("2026-12-17", 73.5),
            e("2026-12-24", 73.0),
        ])
        .unwrap();
        // 2026-12-17 is exactly 7 days before the latest.
        assert!(close(t.change_7d_kg, -0.5));
        assert!(close(t.change_total_kg, -2.0));
        assert!(close(t.min_kg, 73.0));
        assert!(close(t.max_kg, 75.0));
    }

    #[test]
    fn no_seven_day_change_without_older_data() {
        let t = weight_trend(&[e("2026-12-20", 74.0), e("2026-12-24", 73.0)]).unwrap();
        assert_eq!(t.change_7d_kg, None);
        assert!(close(t.change_from_previous_kg, -1.0));
    }

    #[test]
    fn rolling_average_covers_the_last_seven_days() {
        let t = weight_trend(&[
            e("2026-12-17", 80.0), // 7 days before the 24th: outside the window
            e("2026-12-18", 74.0),
            e("2026-12-24", 72.0),
        ])
        .unwrap();
        assert!(close(t.average_7d_kg, 73.0));
        assert!((t.points[0].average_kg - 80.0).abs() < 1e-9);
        assert!((t.points[1].average_kg - 77.0).abs() < 1e-9);
    }

    #[test]
    fn crosses_a_year_boundary() {
        let t = weight_trend(&[e("2026-12-28", 74.0), e("2027-01-04", 73.0)]).unwrap();
        assert!(close(t.change_7d_kg, -1.0));
    }

    #[test]
    fn invalid_date_is_an_error() {
        assert!(weight_trend(&[e("2026-02-30", 70.0)]).is_err());
    }
}
