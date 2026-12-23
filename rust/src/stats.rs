//! Chart data (spec section 7.4). Pure functions; dates are `YYYY-MM-DD`.

use std::collections::BTreeMap;

use crate::api::model::{
    DateError, ExerciseStats, SessionRecord, SetRecord, StatPoint, WeekSummary,
};
use crate::date;

/// Estimated one-rep max with the Epley formula: `w * (1 + reps / 30)`.
/// One rep is the weight itself; zero reps or no weight gives 0.
pub fn estimate_1rm(weight_kg: f64, reps: u32) -> f64 {
    match reps {
        0 => 0.0,
        1 => weight_kg.max(0.0),
        r => weight_kg.max(0.0) * (1.0 + f64::from(r) / 30.0),
    }
}

/// Heaviest weight and best e1RM per date, oldest first. Sets without weight
/// or reps are ignored. Expects the sets of a single exercise.
pub fn exercise_stats(sets: &[SetRecord]) -> Result<ExerciseStats, DateError> {
    let mut by_date: BTreeMap<date::DayNumber, (f64, f64)> = BTreeMap::new();
    for set in sets {
        let (Some(weight), Some(reps)) = (set.weight_kg, set.reps) else {
            continue;
        };
        if reps == 0 {
            continue;
        }
        let day = date::parse(&set.date)?;
        let e1rm = estimate_1rm(weight, reps);
        let entry = by_date.entry(day).or_insert((weight, e1rm));
        entry.0 = entry.0.max(weight);
        entry.1 = entry.1.max(e1rm);
    }
    let points: Vec<StatPoint> = by_date
        .into_iter()
        .map(|(day, (max_weight_kg, best_e1rm_kg))| StatPoint {
            date: date::format(day),
            max_weight_kg,
            best_e1rm_kg,
        })
        .collect();
    Ok(ExerciseStats {
        best_weight_kg: points.iter().map(|p| p.max_weight_kg).reduce(f64::max),
        best_e1rm_kg: points.iter().map(|p| p.best_e1rm_kg).reduce(f64::max),
        points,
    })
}

/// Sessions and volume per week (Monday to Sunday), oldest first, with empty
/// weeks in between filled with zeros so the chart has no gaps.
pub fn weekly_summary(
    sessions: &[SessionRecord],
    sets: &[SetRecord],
) -> Result<Vec<WeekSummary>, DateError> {
    let mut weeks: BTreeMap<date::DayNumber, (u32, f64)> = BTreeMap::new();
    for session in sessions {
        let week = date::monday_of(date::parse(&session.date)?);
        weeks.entry(week).or_default().0 += 1;
    }
    for set in sets {
        let week = date::monday_of(date::parse(&set.date)?);
        let volume = match (set.weight_kg, set.reps) {
            (Some(w), Some(r)) => w.max(0.0) * f64::from(r),
            _ => 0.0,
        };
        weeks.entry(week).or_default().1 += volume;
    }
    let (Some(&first), Some(&last)) = (weeks.keys().next(), weeks.keys().next_back()) else {
        return Ok(vec![]);
    };
    Ok((0..=(last - first) / 7)
        .map(|i| {
            let week = first + i * 7;
            let (session_count, volume_kg) = weeks.get(&week).copied().unwrap_or_default();
            WeekSummary {
                week_start: date::format(week),
                session_count,
                volume_kg,
            }
        })
        .collect())
}

#[cfg(test)]
mod tests {
    use super::*;

    fn set(date: &str, weight: Option<f64>, reps: Option<u32>) -> SetRecord {
        SetRecord {
            session_id: format!("s-{date}"),
            date: date.to_owned(),
            exercise_code: "022".to_owned(),
            set_number: 1,
            weight_kg: weight,
            reps,
        }
    }

    fn session(date: &str) -> SessionRecord {
        SessionRecord {
            id: format!("s-{date}"),
            date: date.to_owned(),
        }
    }

    fn close(a: f64, b: f64) -> bool {
        (a - b).abs() < 1e-9
    }

    #[test]
    fn epley() {
        assert!(close(estimate_1rm(100.0, 10), 100.0 * (1.0 + 10.0 / 30.0)));
        assert!(close(estimate_1rm(60.0, 5), 70.0));
        assert_eq!(estimate_1rm(80.0, 1), 80.0);
        assert_eq!(estimate_1rm(80.0, 0), 0.0);
        assert_eq!(estimate_1rm(-5.0, 10), 0.0);
    }

    #[test]
    fn stats_group_by_date_and_ignore_incomplete_sets() {
        let sets = [
            set("2026-12-30", Some(45.0), Some(8)),
            set("2026-12-23", Some(40.0), Some(12)),
            set("2026-12-23", Some(42.5), Some(8)),
            set("2026-12-23", None, Some(12)),
            set("2026-12-23", Some(100.0), Some(0)),
        ];
        let stats = exercise_stats(&sets).unwrap();
        assert_eq!(stats.points.len(), 2);
        let first = &stats.points[0];
        assert_eq!(first.date, "2026-12-23");
        assert_eq!(first.max_weight_kg, 42.5);
        // 40 x 12 = 56.0 beats 42.5 x 8 = 53.83
        assert!(close(first.best_e1rm_kg, 56.0));
        assert_eq!(stats.points[1].date, "2026-12-30");
        assert_eq!(stats.best_weight_kg, Some(45.0));
        assert!(close(stats.best_e1rm_kg.unwrap(), 57.0));
    }

    #[test]
    fn stats_empty_and_bad_date() {
        let empty = exercise_stats(&[]).unwrap();
        assert!(empty.points.is_empty());
        assert_eq!(empty.best_weight_kg, None);
        assert!(exercise_stats(&[set("23-12-2026", Some(40.0), Some(10))]).is_err());
    }

    #[test]
    fn weekly_summary_counts_sessions_and_volume_and_fills_gaps() {
        let sessions = [
            session("2026-12-21"),
            session("2026-12-23"),
            session("2027-01-06"),
        ];
        let sets = [
            set("2026-12-21", Some(40.0), Some(10)), // 400
            set("2026-12-23", Some(20.0), Some(12)), // 240
            set("2026-12-23", None, Some(12)),       // 0
            set("2027-01-06", Some(50.0), Some(5)),  // 250
        ];
        let weeks = weekly_summary(&sessions, &sets).unwrap();
        let summary: Vec<(&str, u32, f64)> = weeks
            .iter()
            .map(|w| (w.week_start.as_str(), w.session_count, w.volume_kg))
            .collect();
        assert_eq!(
            summary,
            vec![
                ("2026-12-21", 2, 640.0),
                ("2026-12-28", 0, 0.0),
                ("2027-01-04", 1, 250.0)
            ]
        );
    }

    #[test]
    fn weekly_summary_empty() {
        assert!(weekly_summary(&[], &[]).unwrap().is_empty());
    }
}
