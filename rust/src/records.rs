//! Personal records and session comparison (spec 6). Pure.

use std::collections::{BTreeMap, HashMap};

use crate::api::model::{
    DateError, OverloadEntry, PersonalRecord, RecordKind, SessionComparison, SetRecord,
};
use crate::date;
use crate::stats::estimate_1rm;

const EPS: f64 = 0.01;

/// Every personal record in `sets`, newest first. The first day of an
/// exercise sets the baseline and is not a record. At most one record per
/// exercise and day: a heavier weight wins over a better e1RM.
pub fn personal_records(sets: &[SetRecord]) -> Result<Vec<PersonalRecord>, DateError> {
    let mut days: BTreeMap<(&str, date::DayNumber), Vec<(f64, u32)>> = BTreeMap::new();
    for set in sets {
        let (Some(weight), Some(reps)) = (set.weight_kg, set.reps) else {
            continue;
        };
        if reps == 0 || weight <= 0.0 {
            continue;
        }
        let key = (set.exercise_code.as_str(), date::parse(&set.date)?);
        days.entry(key).or_default().push((weight, reps));
    }
    let mut best: HashMap<&str, (f64, f64)> = HashMap::new();
    let mut records: Vec<(date::DayNumber, PersonalRecord)> = vec![];
    for ((code, day), done) in days {
        let heaviest = done
            .iter()
            .copied()
            .reduce(|a, b| if (b.0, b.1) > (a.0, a.1) { b } else { a })
            .expect("at least one set per day");
        let strongest = done
            .iter()
            .copied()
            .reduce(|a, b| {
                if estimate_1rm(b.0, b.1) > estimate_1rm(a.0, a.1) {
                    b
                } else {
                    a
                }
            })
            .expect("at least one set per day");
        let e1rm = estimate_1rm(strongest.0, strongest.1);
        let Some((old_weight, old_e1rm)) = best.get(code).copied() else {
            best.insert(code, (heaviest.0, e1rm));
            continue;
        };
        let kind = check_record(Some(old_weight), Some(old_e1rm), heaviest.0, heaviest.1)
            .filter(|k| *k == RecordKind::Weight)
            .or_else(|| check_record(Some(old_weight), Some(old_e1rm), strongest.0, strongest.1));
        if let Some(kind) = kind {
            let ((weight_kg, reps), value_kg, previous_kg) = match kind {
                RecordKind::Weight => (heaviest, heaviest.0, old_weight),
                RecordKind::OneRepMax => (strongest, e1rm, old_e1rm),
            };
            records.push((
                day,
                PersonalRecord {
                    exercise_code: code.to_owned(),
                    date: date::format(day),
                    kind,
                    weight_kg,
                    reps,
                    value_kg,
                    previous_kg,
                },
            ));
        }
        best.insert(code, (old_weight.max(heaviest.0), old_e1rm.max(e1rm)));
    }
    records.sort_by_key(|r| std::cmp::Reverse(r.0));
    Ok(records.into_iter().map(|(_, r)| r).collect())
}

/// Whether a set beats the best values so far. `None` for the first time an
/// exercise is done: there is nothing to beat yet.
pub fn check_record(
    best_weight_kg: Option<f64>,
    best_e1rm_kg: Option<f64>,
    weight_kg: f64,
    reps: u32,
) -> Option<RecordKind> {
    let (best_weight, best_e1rm) = (best_weight_kg?, best_e1rm_kg?);
    if reps == 0 {
        None
    } else if weight_kg > best_weight + EPS {
        Some(RecordKind::Weight)
    } else if estimate_1rm(weight_kg, reps) > best_e1rm + EPS {
        Some(RecordKind::OneRepMax)
    } else {
        None
    }
}

/// Progressive overload per exercise (owner, 2026-12-29): it counts when the
/// last set of a session is heavier than its first. Sets without a weight are
/// left out. Latest trained first.
pub fn overload_report(sets: &[SetRecord]) -> Result<Vec<OverloadEntry>, DateError> {
    // Per exercise and day: set number → weight.
    let mut days: BTreeMap<(&str, date::DayNumber), BTreeMap<u32, f64>> = BTreeMap::new();
    for set in sets {
        let (Some(weight), Some(1..)) = (set.weight_kg, set.reps) else {
            continue;
        };
        if weight <= 0.0 {
            continue;
        }
        let key = (set.exercise_code.as_str(), date::parse(&set.date)?);
        days.entry(key).or_default().insert(set.set_number, weight);
    }
    let mut entries: BTreeMap<&str, (date::DayNumber, OverloadEntry)> = BTreeMap::new();
    // Days come oldest first, so the latest one stays.
    for ((code, day), weights) in days {
        let mut by_set = weights.values().copied();
        let first_kg = by_set.next().expect("at least one set per day");
        let last_kg = by_set.next_back().unwrap_or(first_kg);
        let heaviest = weights.values().copied().fold(0.0, f64::max);
        let overloaded = last_kg > first_kg + EPS;
        let before = entries.get(code).map(|(_, e)| e);
        let entry = OverloadEntry {
            exercise_code: code.to_owned(),
            date: date::format(day),
            first_kg,
            last_kg,
            best_kg: before.map_or(heaviest, |e| e.best_kg.max(heaviest)),
            overloaded,
            overload_count: before.map_or(0, |e| e.overload_count) + u32::from(overloaded),
        };
        entries.insert(code, (day, entry));
    }
    let mut list: Vec<_> = entries.into_values().collect();
    list.sort_by_key(|(day, _)| std::cmp::Reverse(*day));
    Ok(list.into_iter().map(|(_, e)| e).collect())
}

/// Volume and best weights against the previous session of the same type.
pub fn compare_sessions(current: &[SetRecord], previous: &[SetRecord]) -> SessionComparison {
    let volume_kg = volume(current);
    if previous.is_empty() {
        return SessionComparison {
            volume_kg,
            previous_volume_kg: None,
            change_percent: None,
            heavier_codes: vec![],
            message: "First one of this kind. Next time there is something to beat.".to_owned(),
        };
    }
    let (now, before) = (best_weights(current), best_weights(previous));
    let heavier_codes: Vec<String> = now
        .iter()
        .filter(|(code, weight)| before.get(*code).is_some_and(|old| **weight > old + EPS))
        .map(|(code, _)| (*code).to_owned())
        .collect();
    let previous_volume = volume(previous);
    let change_percent =
        (previous_volume > 0.0).then_some((volume_kg / previous_volume - 1.0) * 100.0);
    let message = match (heavier_codes.len(), change_percent) {
        (0, Some(c)) if c >= 1.0 => "More total work than last time.".to_owned(),
        (0, Some(c)) if c <= -1.0 => "Lighter than last time. Showing up still counts.".to_owned(),
        (0, _) => "Right on par with last time.".to_owned(),
        (1, _) => "You went heavier on 1 exercise.".to_owned(),
        (n, _) => format!("You went heavier on {n} exercises."),
    };
    SessionComparison {
        volume_kg,
        previous_volume_kg: Some(previous_volume),
        change_percent,
        heavier_codes,
        message,
    }
}

fn volume(sets: &[SetRecord]) -> f64 {
    sets.iter()
        .filter_map(|s| Some(s.weight_kg?.max(0.0) * f64::from(s.reps?)))
        .sum()
}

fn best_weights(sets: &[SetRecord]) -> BTreeMap<&str, f64> {
    let mut best = BTreeMap::new();
    for s in sets {
        if let (Some(w), Some(1..)) = (s.weight_kg, s.reps) {
            let entry = best.entry(s.exercise_code.as_str()).or_insert(w);
            *entry = f64::max(*entry, w);
        }
    }
    best
}

/// Everyday things to picture a lifted volume: (kg, one, many).
const THINGS: [(f64, &str, &str); 11] = [
    (70.0, "a washing machine", "washing machines"),
    (200.0, "a big motorbike", "big motorbikes"),
    (480.0, "a grand piano", "grand pianos"),
    (1_200.0, "a small car", "small cars"),
    (2_300.0, "a white rhino", "white rhinos"),
    (6_000.0, "an African elephant", "African elephants"),
    (12_000.0, "a double-decker bus", "double-decker buses"),
    (41_000.0, "an empty Boeing 737", "empty Boeing 737s"),
    (78_000.0, "a Space Shuttle", "Space Shuttles"),
    (140_000.0, "a blue whale", "blue whales"),
    (
        400_000.0,
        "the International Space Station",
        "International Space Stations",
    ),
];

/// "about 3 grand pianos". Empty below the lightest thing.
pub fn volume_picture(volume_kg: f64) -> String {
    let Some((weight, one, many)) = THINGS.iter().rev().find(|(w, _, _)| *w <= volume_kg) else {
        return String::new();
    };
    match (volume_kg / weight).round() as u64 {
        0 | 1 => format!("about {one}"),
        n => format!("about {n} {many}"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn set(date: &str, code: &str, weight: f64, reps: u32) -> SetRecord {
        SetRecord {
            session_id: date.to_owned(),
            date: date.to_owned(),
            exercise_code: code.to_owned(),
            set_number: 1,
            weight_kg: Some(weight),
            reps: Some(reps),
        }
    }

    #[test]
    fn first_day_is_the_baseline() {
        let sets = [
            set("2026-12-01", "022", 40.0, 10),
            set("2026-12-01", "022", 45.0, 8),
        ];
        assert!(personal_records(&sets).unwrap().is_empty());
    }

    #[test]
    fn finds_weight_and_e1rm_records_newest_first() {
        let sets = [
            set("2026-12-15", "022", 45.0, 8), // heavier
            set("2026-12-01", "022", 40.0, 10),
            set("2026-12-08", "022", 40.0, 12), // more reps
            set("2026-12-22", "022", 45.0, 8),  // equal: no record
        ];
        let records = personal_records(&sets).unwrap();
        let summary: Vec<(&str, RecordKind, f64, u32)> = records
            .iter()
            .map(|r| (r.date.as_str(), r.kind, r.weight_kg, r.reps))
            .collect();
        assert_eq!(
            summary,
            vec![
                ("2026-12-15", RecordKind::Weight, 45.0, 8),
                ("2026-12-08", RecordKind::OneRepMax, 40.0, 12),
            ]
        );
        assert_eq!(records[0].previous_kg, 40.0);
    }

    #[test]
    fn heavy_low_rep_set_is_a_weight_record_even_with_a_lower_e1rm() {
        let sets = [
            set("2026-12-01", "022", 40.0, 12), // e1RM 56
            set("2026-12-08", "022", 50.0, 1),  // e1RM 50
        ];
        let records = personal_records(&sets).unwrap();
        assert_eq!(records.len(), 1);
        assert_eq!(
            (records[0].kind, records[0].value_kg),
            (RecordKind::Weight, 50.0)
        );
    }

    #[test]
    fn overload_is_a_last_set_heavier_than_the_first() {
        let numbered = |date: &str, code: &str, weights: &[f64]| -> Vec<SetRecord> {
            weights
                .iter()
                .enumerate()
                .map(|(i, w)| SetRecord {
                    set_number: i as u32 + 1,
                    ..set(date, code, *w, 10)
                })
                .collect()
        };
        let mut sets = numbered("2026-12-08", "022", &[40.0, 40.0, 50.0]);
        sets.extend(numbered("2026-12-01", "022", &[40.0, 40.0, 45.0]));
        // Lighter and equal last sets are no overload, but keep the weights.
        sets.extend(numbered("2026-12-15", "022", &[45.0, 45.0, 40.0]));
        sets.extend(numbered("2026-12-16", "028", &[20.0, 20.0]));
        sets.extend(numbered("2026-12-14", "030", &[10.0, 12.5]));
        sets.extend(numbered("2026-12-14", "040", &[0.0]));
        sets.reverse();
        let report = overload_report(&sets).unwrap();
        let summary: Vec<_> = report
            .iter()
            .map(|e| {
                (
                    e.exercise_code.as_str(),
                    (e.first_kg, e.last_kg, e.best_kg),
                    e.overloaded,
                    e.overload_count,
                )
            })
            .collect();
        assert_eq!(
            summary,
            vec![
                ("028", (20.0, 20.0, 20.0), false, 0),
                ("022", (45.0, 40.0, 50.0), false, 2),
                ("030", (10.0, 12.5, 12.5), true, 1),
            ]
        );
        assert_eq!(report[1].date, "2026-12-15");
        assert!(overload_report(&[]).unwrap().is_empty());
    }

    #[test]
    fn live_check() {
        assert_eq!(check_record(None, None, 40.0, 10), None);
        let best = (Some(40.0), Some(53.33));
        assert_eq!(
            check_record(best.0, best.1, 42.5, 6),
            Some(RecordKind::Weight)
        );
        assert_eq!(
            check_record(best.0, best.1, 40.0, 11),
            Some(RecordKind::OneRepMax)
        );
        assert_eq!(check_record(best.0, best.1, 40.0, 10), None);
        assert_eq!(check_record(best.0, best.1, 50.0, 0), None);
    }

    #[test]
    fn compares_with_the_previous_session() {
        let previous = [
            set("2026-12-20", "022", 40.0, 10),
            set("2026-12-20", "028", 20.0, 10),
        ];
        let current = [
            set("2026-12-27", "022", 45.0, 10),
            set("2026-12-27", "028", 20.0, 10),
        ];
        let result = compare_sessions(&current, &previous);
        assert_eq!(result.heavier_codes, vec!["022"]);
        assert_eq!(result.previous_volume_kg, Some(600.0));
        assert!((result.change_percent.unwrap() - 8.333).abs() < 0.01);
        assert_eq!(result.message, "You went heavier on 1 exercise.");
        assert_eq!(compare_sessions(&current, &[]).change_percent, None);
        assert!(compare_sessions(&previous, &current)
            .message
            .starts_with("Lighter"));
    }

    #[test]
    fn pictures_a_volume() {
        assert_eq!(volume_picture(20.0), "");
        assert_eq!(volume_picture(75.0), "about a washing machine");
        assert_eq!(volume_picture(1_000.0), "about 2 grand pianos");
        assert_eq!(volume_picture(5_100.0), "about 2 white rhinos");
        assert_eq!(volume_picture(6_100.0), "about an African elephant");
    }
}
