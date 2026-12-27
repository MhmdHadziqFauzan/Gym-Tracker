//! Double progression and deload (spec sections 3 and 6). Pure functions.

use crate::api::model::DateError;
use crate::api::model::{ExerciseKind, LoadConfig, LoadType, SetResult, Suggestion, Target};
use crate::date;

/// Week of the deload cycle.
pub const DELOAD_WEEK: u32 = 6;
/// Deload: weight minus 15 %, rounded down to a valid step.
const DELOAD_FACTOR: f64 = 0.85;
/// Tolerance for comparing weights such as 12.5 that come from user input.
const EPS: f64 = 1e-6;

/// Suggestion for the next session, from the previous session of the same
/// exercise.
///
/// Rules, in order:
/// 1. Week 6 of the cycle: deload (-15 % rounded down, one set fewer, min 1).
///    Without any logged weight there is nothing to deload, so rule 2 applies.
/// 2. No set with both weight and reps: [`Suggestion::NoData`].
/// 3. Fewer complete sets than planned: hold ("finish every set first").
/// 4. Every set reached the top of the rep range with reps in reserve (RIR
///    empty or >= 1): increase to [`next_weight`]. If there is no heavier step
///    (last dumbbell, cardio) it becomes a hold instead.
/// 5. Otherwise hold the heaviest weight of the previous session.
///
/// Top set (2026-12-24): the owner often loads the last set heavier to train
/// to failure. When the last set is heavier than every other set, it still
/// counts for rule 3, but rules 1, 4 and 5 use the other sets (the working
/// weight), so a heavy last set with fewer reps does not block progress.
pub fn suggest_next(
    target: Target,
    last_session: &[SetResult],
    load: &LoadConfig,
    week_in_cycle: u32,
) -> Suggestion {
    let complete: Vec<(f64, u32, Option<u8>)> = last_session
        .iter()
        .filter_map(|s| Some((s.weight_kg?, s.reps?, s.rir)))
        .collect();
    if complete.is_empty() {
        return Suggestion::NoData;
    }
    let work = working_sets(&complete);
    let heaviest = work
        .iter()
        .map(|&(w, _, _)| w)
        .fold(f64::NEG_INFINITY, f64::max);

    if week_in_cycle == DELOAD_WEEK {
        let to_kg = deload_weight(heaviest, load);
        let sets = target.sets.saturating_sub(1).max(1);
        return Suggestion::Deload {
            to_kg,
            sets,
            reason: format!(
                "Deload week: drop to {} kg and do {} so your body can recover.",
                kg(to_kg),
                plural_sets(sets)
            ),
        };
    }

    let done = complete.len() as u32;
    if done < target.sets {
        return Suggestion::Hold {
            weight_kg: heaviest,
            reason: format!(
                "Finish all {} first (last time {}) before adding weight.",
                plural_sets(target.sets),
                plural_sets(done)
            ),
        };
    }

    let all_reached = work.iter().all(|&(_, reps, _)| reps >= target.reps_max);
    if !all_reached {
        return Suggestion::Hold {
            weight_kg: heaviest,
            reason: format!(
                "Stay at {} kg until every set reaches {} reps.",
                kg(heaviest),
                target.reps_max
            ),
        };
    }

    let has_reserve = work.iter().all(|&(_, _, rir)| rir.is_none_or(|r| r >= 1));
    if !has_reserve {
        return Suggestion::Hold {
            weight_kg: heaviest,
            reason: format!(
                "Rep target reached, but with nothing left in the tank (RIR 0). Stay at {} kg for now.",
                kg(heaviest)
            ),
        };
    }

    let to_kg = next_weight(heaviest, load);
    if to_kg <= heaviest + EPS {
        return Suggestion::Hold {
            weight_kg: heaviest,
            reason:
                "Already at the heaviest weight for this machine. Add reps or switch variation."
                    .to_owned(),
        };
    }
    Suggestion::Increase {
        from_kg: heaviest,
        to_kg,
        reason: format!(
            "Every set reached {} reps. Go up from {} to {} kg.",
            target.reps_max,
            kg(heaviest),
            kg(to_kg)
        ),
    }
}

/// The sets at the working weight: all sets, or all but the last when the
/// last one is a heavier top set.
fn working_sets(complete: &[(f64, u32, Option<u8>)]) -> &[(f64, u32, Option<u8>)] {
    let Some((&(last, _, _), others)) = complete.split_last() else {
        return complete;
    };
    let others_max = others
        .iter()
        .map(|&(w, _, _)| w)
        .fold(f64::NEG_INFINITY, f64::max);
    if !others.is_empty() && last > others_max + EPS {
        others
    } else {
        complete
    }
}

/// The next heavier weight step. Never returns less than `current_kg`.
pub fn next_weight(current_kg: f64, load: &LoadConfig) -> f64 {
    match load.load_type {
        LoadType::Selectorized | LoadType::PlateLoaded => current_kg + load.increment_kg.max(0.0),
        LoadType::Dumbbell => sorted(&load.dumbbell_weights_kg)
            .into_iter()
            .find(|&w| w > current_kg + EPS)
            .unwrap_or(current_kg),
        LoadType::Cardio => current_kg,
    }
}

/// Week 1..=6 of the repeating cycle that starts on `cycle_start`.
/// Dates before the start count as week 1.
pub fn week_in_cycle(cycle_start: &str, today: &str) -> Result<u32, DateError> {
    let days = date::parse(today)? - date::parse(cycle_start)?;
    if days < 0 {
        return Ok(1);
    }
    Ok((days / 7) as u32 % DELOAD_WEEK + 1)
}

/// Default rest between sets, in seconds (spec 3: compound 90-120, isolation
/// 45-60, core 45; the seed stores the upper value).
pub fn default_rest_seconds(kind: ExerciseKind) -> u32 {
    match kind {
        ExerciseKind::Compound => 120,
        ExerciseKind::Isolation => 60,
        ExerciseKind::Core => 45,
        ExerciseKind::Cardio => 0,
    }
}

/// `weight` x 0.85 rounded down to a weight that can actually be loaded, but
/// never below the smallest step (an empty machine is not a deload).
fn deload_weight(weight: f64, load: &LoadConfig) -> f64 {
    let raw = weight * DELOAD_FACTOR;
    match load.load_type {
        LoadType::Selectorized | LoadType::PlateLoaded => {
            let step = load.increment_kg;
            if step <= 0.0 {
                return raw;
            }
            let rounded = ((raw + EPS) / step).floor() * step;
            if rounded > 0.0 {
                rounded
            } else {
                step.min(weight)
            }
        }
        LoadType::Dumbbell => {
            let weights = sorted(&load.dumbbell_weights_kg);
            weights
                .iter()
                .rev()
                .find(|&&w| w <= raw + EPS)
                .or(weights.first())
                .copied()
                .map_or(raw, |w| w.min(weight))
        }
        LoadType::Cardio => weight,
    }
}

fn sorted(weights: &[f64]) -> Vec<f64> {
    let mut v: Vec<f64> = weights.iter().copied().filter(|w| w.is_finite()).collect();
    v.sort_by(f64::total_cmp);
    v
}

/// Number for UI text: `42.5`, `40`.
fn kg(value: f64) -> String {
    let rounded = (value * 100.0).round() / 100.0;
    let text = if rounded.fract().abs() < EPS {
        format!("{}", rounded as i64)
    } else {
        format!("{rounded}")
    };
    text
}

/// `1 set`, `3 sets`.
fn plural_sets(n: u32) -> String {
    if n == 1 {
        "1 set".to_owned()
    } else {
        format!("{n} sets")
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use proptest::prelude::*;

    fn machine(increment: f64) -> LoadConfig {
        LoadConfig {
            load_type: LoadType::Selectorized,
            increment_kg: increment,
            dumbbell_weights_kg: vec![],
        }
    }

    fn dumbbells() -> LoadConfig {
        LoadConfig {
            load_type: LoadType::Dumbbell,
            increment_kg: 0.0,
            // Deliberately unsorted.
            dumbbell_weights_kg: vec![10.0, 2.0, 12.5, 4.0, 6.0, 8.0, 15.0],
        }
    }

    fn set(weight: f64, reps: u32) -> SetResult {
        SetResult {
            weight_kg: Some(weight),
            reps: Some(reps),
            rir: None,
        }
    }

    fn with_rir(weight: f64, reps: u32, rir: u8) -> SetResult {
        SetResult {
            rir: Some(rir),
            ..set(weight, reps)
        }
    }

    const T3X10_12: Target = Target {
        sets: 3,
        reps_min: 10,
        reps_max: 12,
    };

    // ---- suggest_next, rule by rule

    #[test]
    fn rule1_deload_in_week_6() {
        let s = suggest_next(T3X10_12, &[set(50.0, 12); 3], &machine(5.0), 6);
        // 50 * 0.85 = 42.5 -> rounded down to a 5 kg step = 40.
        let Suggestion::Deload {
            to_kg,
            sets,
            reason,
        } = s
        else {
            panic!("expected deload, got {s:?}")
        };
        assert_eq!(to_kg, 40.0);
        assert_eq!(sets, 2);
        assert!(reason.contains("40 kg"), "{reason}");
    }

    #[test]
    fn rule1_deload_keeps_at_least_one_set() {
        let target = Target {
            sets: 1,
            ..T3X10_12
        };
        let s = suggest_next(target, &[set(20.0, 8)], &machine(5.0), 6);
        assert!(matches!(s, Suggestion::Deload { sets: 1, .. }), "{s:?}");
    }

    #[test]
    fn rule1_deload_without_data_is_no_data() {
        let s = suggest_next(T3X10_12, &[], &machine(5.0), 6);
        assert_eq!(s, Suggestion::NoData);
    }

    #[test]
    fn rule2_no_data() {
        assert_eq!(
            suggest_next(T3X10_12, &[], &machine(5.0), 1),
            Suggestion::NoData
        );
        let incomplete = [SetResult {
            weight_kg: Some(40.0),
            reps: None,
            rir: None,
        }];
        assert_eq!(
            suggest_next(T3X10_12, &incomplete, &machine(5.0), 1),
            Suggestion::NoData
        );
    }

    #[test]
    fn rule3_hold_until_every_set_is_done() {
        let s = suggest_next(T3X10_12, &[set(40.0, 12), set(40.0, 12)], &machine(5.0), 1);
        let Suggestion::Hold { weight_kg, reason } = s else {
            panic!("expected hold, got {s:?}")
        };
        assert_eq!(weight_kg, 40.0);
        assert!(reason.contains("Finish all 3 sets"), "{reason}");
    }

    #[test]
    fn rule4_increase_when_every_set_hits_the_top() {
        let s = suggest_next(
            T3X10_12,
            &[set(40.0, 12), set(40.0, 13), set(40.0, 12)],
            &machine(5.0),
            1,
        );
        let Suggestion::Increase {
            from_kg,
            to_kg,
            reason,
        } = s
        else {
            panic!("expected increase, got {s:?}")
        };
        assert_eq!((from_kg, to_kg), (40.0, 45.0));
        assert!(reason.contains("from 40 to 45 kg"), "{reason}");
    }

    #[test]
    fn rule4_rir_one_or_more_still_increases() {
        let sets = [
            with_rir(40.0, 12, 1),
            with_rir(40.0, 12, 2),
            with_rir(40.0, 12, 1),
        ];
        let s = suggest_next(T3X10_12, &sets, &machine(5.0), 1);
        assert!(matches!(s, Suggestion::Increase { .. }), "{s:?}");
    }

    #[test]
    fn rule4_rir_zero_holds() {
        let sets = [
            with_rir(40.0, 12, 1),
            with_rir(40.0, 12, 0),
            with_rir(40.0, 12, 1),
        ];
        let s = suggest_next(T3X10_12, &sets, &machine(5.0), 1);
        assert!(
            matches!(s, Suggestion::Hold { weight_kg, .. } if weight_kg == 40.0),
            "{s:?}"
        );
    }

    #[test]
    fn rule4_last_dumbbell_holds_instead_of_increasing() {
        let s = suggest_next(T3X10_12, &[set(15.0, 12); 3], &dumbbells(), 1);
        let Suggestion::Hold { weight_kg, reason } = s else {
            panic!("expected hold, got {s:?}")
        };
        assert_eq!(weight_kg, 15.0);
        assert!(reason.contains("heaviest"), "{reason}");
    }

    #[test]
    fn rule5_hold_heaviest_when_reps_are_short() {
        let s = suggest_next(
            T3X10_12,
            &[set(45.0, 10), set(40.0, 12), set(40.0, 11)],
            &machine(5.0),
            1,
        );
        let Suggestion::Hold { weight_kg, reason } = s else {
            panic!("expected hold, got {s:?}")
        };
        assert_eq!(weight_kg, 45.0);
        assert!(reason.contains("12 reps"), "{reason}");
    }

    #[test]
    fn heavier_last_set_is_a_top_set() {
        // 40 kg working sets hit the top; the 50 kg top set went to failure.
        let s = suggest_next(
            T3X10_12,
            &[set(40.0, 12), set(40.0, 12), set(50.0, 6)],
            &machine(5.0),
            1,
        );
        let Suggestion::Increase { from_kg, to_kg, .. } = s else {
            panic!("expected increase, got {s:?}")
        };
        assert_eq!((from_kg, to_kg), (40.0, 45.0));
    }

    #[test]
    fn top_set_still_counts_as_a_set() {
        let s = suggest_next(T3X10_12, &[set(40.0, 12), set(50.0, 6)], &machine(5.0), 1);
        let Suggestion::Hold { weight_kg, reason } = s else {
            panic!("expected hold, got {s:?}")
        };
        assert_eq!(weight_kg, 40.0);
        assert!(reason.contains("2 set"), "{reason}");
    }

    #[test]
    fn top_set_holds_the_working_weight_when_reps_are_short() {
        let s = suggest_next(
            T3X10_12,
            &[set(40.0, 12), set(40.0, 10), set(50.0, 6)],
            &machine(5.0),
            1,
        );
        let Suggestion::Hold { weight_kg, .. } = s else {
            panic!("expected hold, got {s:?}")
        };
        assert_eq!(weight_kg, 40.0);
    }

    #[test]
    fn top_set_deload_starts_from_the_working_weight() {
        let s = suggest_next(
            T3X10_12,
            &[set(40.0, 12), set(40.0, 12), set(60.0, 4)],
            &machine(5.0),
            6,
        );
        let Suggestion::Deload { to_kg, .. } = s else {
            panic!("expected deload, got {s:?}")
        };
        assert_eq!(to_kg, 30.0);
    }

    #[test]
    fn weeks_other_than_6_never_deload() {
        for week in [1, 2, 3, 4, 5] {
            let s = suggest_next(T3X10_12, &[set(50.0, 12); 3], &machine(5.0), week);
            assert!(
                !matches!(s, Suggestion::Deload { .. }),
                "week {week}: {s:?}"
            );
        }
    }

    // ---- deload rounding

    #[test]
    fn deload_rounds_down_to_valid_steps() {
        assert_eq!(deload_weight(100.0, &machine(5.0)), 85.0);
        assert_eq!(deload_weight(60.0, &machine(5.0)), 50.0); // 51 -> 50
        assert_eq!(deload_weight(42.5, &machine(2.5)), 35.0); // 36.125 -> 35
                                                              // Plate-loaded uses the same rule.
        let plates = LoadConfig {
            load_type: LoadType::PlateLoaded,
            ..machine(5.0)
        };
        assert_eq!(deload_weight(30.0, &plates), 25.0); // 25.5 -> 25
    }

    #[test]
    fn deload_never_goes_below_the_smallest_step() {
        assert_eq!(deload_weight(5.0, &machine(5.0)), 5.0); // 4.25 -> 0 -> 5
        assert_eq!(deload_weight(2.5, &machine(5.0)), 2.5); // not above current
    }

    #[test]
    fn deload_dumbbells_pick_the_next_lighter_pair() {
        assert_eq!(deload_weight(12.5, &dumbbells()), 10.0); // 10.625 -> 10
        assert_eq!(deload_weight(10.0, &dumbbells()), 8.0); // 8.5 -> 8
        assert_eq!(deload_weight(2.0, &dumbbells()), 2.0); // lightest stays
    }

    // ---- next_weight

    #[test]
    fn next_weight_per_load_type() {
        assert_eq!(next_weight(40.0, &machine(5.0)), 45.0);
        assert_eq!(next_weight(8.0, &dumbbells()), 10.0);
        assert_eq!(next_weight(10.0, &dumbbells()), 12.5);
        assert_eq!(next_weight(11.0, &dumbbells()), 12.5); // off-list weight
        assert_eq!(next_weight(15.0, &dumbbells()), 15.0); // top of the rack
        let cardio = LoadConfig {
            load_type: LoadType::Cardio,
            ..machine(5.0)
        };
        assert_eq!(next_weight(3.0, &cardio), 3.0);
    }

    proptest! {
        #[test]
        fn next_weight_never_decreases(
            current in 0.0f64..500.0,
            increment in -10.0f64..25.0,
            rack in proptest::collection::vec(0.5f64..60.0, 0..15),
            kind in 0u8..4,
        ) {
            let load_type = [LoadType::Selectorized, LoadType::PlateLoaded, LoadType::Dumbbell, LoadType::Cardio][kind as usize];
            let load = LoadConfig { load_type, increment_kg: increment, dumbbell_weights_kg: rack };
            prop_assert!(next_weight(current, &load) >= current);
        }

        #[test]
        fn deload_never_exceeds_the_current_weight(
            current in 0.5f64..500.0,
            increment in 0.5f64..25.0,
            rack in proptest::collection::vec(0.5f64..60.0, 1..15),
        ) {
            prop_assert!(deload_weight(current, &machine(increment)) <= current + EPS);
            let load = LoadConfig { load_type: LoadType::Dumbbell, increment_kg: 0.0, dumbbell_weights_kg: rack };
            prop_assert!(deload_weight(current, &load) <= current + EPS);
        }
    }

    // ---- week_in_cycle

    #[test]
    fn week_in_cycle_counts_1_to_6_and_repeats() {
        let start = "2026-12-21";
        assert_eq!(week_in_cycle(start, "2026-12-21"), Ok(1));
        assert_eq!(week_in_cycle(start, "2026-12-27"), Ok(1));
        assert_eq!(week_in_cycle(start, "2026-12-28"), Ok(2));
        assert_eq!(week_in_cycle(start, "2027-01-25"), Ok(6)); // crosses the year
        assert_eq!(week_in_cycle(start, "2027-01-31"), Ok(6));
        assert_eq!(week_in_cycle(start, "2027-02-01"), Ok(1)); // repeats
    }

    #[test]
    fn week_in_cycle_across_months_and_leap_years() {
        assert_eq!(week_in_cycle("2028-02-01", "2028-02-29"), Ok(5));
        assert_eq!(week_in_cycle("2028-02-01", "2028-03-07"), Ok(6));
        assert_eq!(week_in_cycle("2026-01-31", "2026-03-01"), Ok(5));
    }

    #[test]
    fn week_in_cycle_before_start_and_bad_dates() {
        assert_eq!(week_in_cycle("2026-12-21", "2026-12-01"), Ok(1));
        assert!(week_in_cycle("2026-12-21", "kemarin").is_err());
        assert!(week_in_cycle("2026-02-30", "2026-12-21").is_err());
    }

    // ---- misc

    #[test]
    fn default_rest_per_kind() {
        assert_eq!(default_rest_seconds(ExerciseKind::Compound), 120);
        assert_eq!(default_rest_seconds(ExerciseKind::Isolation), 60);
        assert_eq!(default_rest_seconds(ExerciseKind::Core), 45);
        assert_eq!(default_rest_seconds(ExerciseKind::Cardio), 0);
    }

    #[test]
    fn kg_uses_a_decimal_point() {
        assert_eq!(kg(40.0), "40");
        assert_eq!(kg(42.5), "42.5");
        assert_eq!(kg(12.25), "12.25");
    }
}
