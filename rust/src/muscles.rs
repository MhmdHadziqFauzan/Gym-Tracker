//! Muscle load and recovery estimate (spec 6, body map). Pure.
//!
//! The estimate only knows the logged sets: a muscle is "used up" after
//! [`FULL_LOAD_SETS`] effective sets and rests over four days ([`DECAY`]).

use std::collections::HashMap;

use crate::api::model::{DateError, ExerciseMuscles, Muscle, MuscleLoad, MuscleState, SetRecord};
use crate::date;

const PRIMARY: f64 = 1.0;
const SECONDARY: f64 = 0.5;
/// Effective sets in one day that leave a muscle at 0 % recovery.
const FULL_LOAD_SETS: f64 = 8.0;
/// Share of the load still felt 0, 1, 2 and 3 days later.
const DECAY: [f64; 4] = [1.0, 0.65, 0.3, 0.1];
const FRESH_FROM: f64 = 0.75;
const TIRED_BELOW: f64 = 0.4;

pub const ALL: [Muscle; 15] = [
    Muscle::Chest,
    Muscle::Shoulders,
    Muscle::RearDelts,
    Muscle::Biceps,
    Muscle::Triceps,
    Muscle::Forearms,
    Muscle::Lats,
    Muscle::UpperBack,
    Muscle::Traps,
    Muscle::LowerBack,
    Muscle::Abs,
    Muscle::Glutes,
    Muscle::Quads,
    Muscle::Hamstrings,
    Muscle::Calves,
];

/// One entry per muscle, in [`ALL`] order. Sets after `today`, without reps
/// or of unknown exercises are ignored.
pub fn muscle_report(
    sets: &[SetRecord],
    exercises: &[ExerciseMuscles],
    today: &str,
) -> Result<Vec<MuscleLoad>, DateError> {
    let today = date::parse(today)?;
    let by_code: HashMap<&str, &ExerciseMuscles> = exercises
        .iter()
        .map(|e| (e.exercise_code.as_str(), e))
        .collect();
    // (sets in 7 days, remaining load, last day)
    let mut work: HashMap<Muscle, (f64, f64, date::DayNumber)> = HashMap::new();
    for set in sets {
        let day = date::parse(&set.date)?;
        let age = today - day;
        if age < 0 || set.reps.unwrap_or(0) == 0 {
            continue;
        }
        let Some(exercise) = by_code.get(set.exercise_code.as_str()) else {
            continue;
        };
        let shares = (exercise.primary.iter().map(|m| (*m, PRIMARY)))
            .chain(exercise.secondary.iter().map(|m| (*m, SECONDARY)));
        for (muscle, share) in shares {
            let entry = work.entry(muscle).or_insert((0.0, 0.0, day));
            if age < 7 {
                entry.0 += share;
            }
            entry.1 += share * DECAY.get(age as usize).copied().unwrap_or(0.0);
            entry.2 = entry.2.max(day);
        }
    }
    Ok(ALL
        .iter()
        .map(|&muscle| {
            let found = work.get(&muscle);
            let (sets_7d, load, _) = found.copied().unwrap_or((0.0, 0.0, 0));
            let recovery = 1.0 - (load / FULL_LOAD_SETS).min(1.0);
            MuscleLoad {
                muscle,
                sets_7d,
                recovery,
                state: state_of(recovery),
                days_since: found.map(|f| (today - f.2) as u32),
            }
        })
        .collect())
}

fn state_of(recovery: f64) -> MuscleState {
    if recovery >= FRESH_FROM {
        MuscleState::Fresh
    } else if recovery < TIRED_BELOW {
        MuscleState::Tired
    } else {
        MuscleState::Recovering
    }
}

/// How ready a training day is: mean recovery of its muscles, counting a
/// muscle once per exercise that targets it. 1 without any exercise.
pub fn day_readiness(loads: &[MuscleLoad], day: &[ExerciseMuscles]) -> f64 {
    let recovery: HashMap<Muscle, f64> = loads.iter().map(|l| (l.muscle, l.recovery)).collect();
    let values: Vec<f64> = day
        .iter()
        .flat_map(|e| &e.primary)
        .map(|m| recovery.get(m).copied().unwrap_or(1.0))
        .collect();
    if values.is_empty() {
        return 1.0;
    }
    values.iter().sum::<f64>() / values.len() as f64
}

#[cfg(test)]
mod tests {
    use super::*;

    fn sets(date: &str, code: &str, count: u32) -> Vec<SetRecord> {
        (1..=count)
            .map(|n| SetRecord {
                session_id: date.to_owned(),
                date: date.to_owned(),
                exercise_code: code.to_owned(),
                set_number: n,
                weight_kg: Some(40.0),
                reps: Some(10),
            })
            .collect()
    }

    fn press() -> ExerciseMuscles {
        ExerciseMuscles {
            exercise_code: "022".into(),
            primary: vec![Muscle::Chest],
            secondary: vec![Muscle::Triceps],
        }
    }

    fn of(report: &[MuscleLoad], muscle: Muscle) -> MuscleLoad {
        report.iter().find(|l| l.muscle == muscle).unwrap().clone()
    }

    #[test]
    fn no_sets_means_everything_is_fresh() {
        let report = muscle_report(&[], &[press()], "2026-12-27").unwrap();
        assert_eq!(report.len(), 15);
        assert!(report
            .iter()
            .all(|l| l.recovery == 1.0 && l.state == MuscleState::Fresh && l.days_since.is_none()));
    }

    #[test]
    fn secondary_muscles_get_half_a_set() {
        let report =
            muscle_report(&sets("2026-12-27", "022", 4), &[press()], "2026-12-27").unwrap();
        let (chest, triceps) = (of(&report, Muscle::Chest), of(&report, Muscle::Triceps));
        assert_eq!((chest.sets_7d, triceps.sets_7d), (4.0, 2.0));
        assert_eq!(chest.recovery, 0.5);
        assert_eq!(chest.state, MuscleState::Recovering);
        assert_eq!(triceps.recovery, 0.75);
        assert_eq!(chest.days_since, Some(0));
    }

    #[test]
    fn recovers_day_by_day_and_is_fresh_after_four() {
        let logged = sets("2026-12-20", "022", 10);
        let recovery = |today: &str| {
            of(
                &muscle_report(&logged, &[press()], today).unwrap(),
                Muscle::Chest,
            )
        };
        assert_eq!(recovery("2026-12-20").state, MuscleState::Tired);
        assert_eq!(recovery("2026-12-20").recovery, 0.0);
        let days: Vec<f64> = [
            "2026-12-20",
            "2026-12-21",
            "2026-12-22",
            "2026-12-23",
            "2026-12-24",
        ]
        .iter()
        .map(|d| recovery(d).recovery)
        .collect();
        assert!(days.windows(2).all(|w| w[1] > w[0]), "{days:?}");
        assert_eq!(recovery("2026-12-24").recovery, 1.0);
        // Out of the 7-day window, but the last day is still known.
        assert_eq!(recovery("2026-12-27").sets_7d, 0.0);
        assert_eq!(recovery("2026-12-27").days_since, Some(7));
    }

    #[test]
    fn ignores_future_empty_and_unknown_sets() {
        let mut logged = sets("2026-12-28", "022", 3);
        logged.extend(sets("2026-12-27", "999", 3));
        logged.extend(
            sets("2026-12-27", "022", 1)
                .into_iter()
                .map(|s| SetRecord { reps: None, ..s }),
        );
        let report = muscle_report(&logged, &[press()], "2026-12-27").unwrap();
        assert!(report.iter().all(|l| l.sets_7d == 0.0));
        assert!(muscle_report(&sets("27-12-2026", "022", 1), &[press()], "2026-12-27").is_err());
    }

    #[test]
    fn readiness_is_the_mean_of_the_day() {
        let squat = ExerciseMuscles {
            exercise_code: "057".into(),
            primary: vec![Muscle::Quads],
            secondary: vec![],
        };
        let report =
            muscle_report(&sets("2026-12-27", "022", 8), &[press()], "2026-12-27").unwrap();
        assert_eq!(day_readiness(&report, &[press()]), 0.0);
        assert_eq!(day_readiness(&report, &[press(), squat.clone()]), 0.5);
        assert_eq!(day_readiness(&report, &[squat]), 1.0);
        assert_eq!(day_readiness(&report, &[]), 1.0);
    }
}
