//! Plates per side and warm-up sets (spec 6). Pure.

use crate::api::model::{LoadConfig, LoadType, PlateLoad, WarmupSet};

const EPS: f64 = 1e-6;

/// Plates for each side of `total_kg` (both sides together, as logged),
/// heaviest first. What cannot be made is returned as `missing_kg`.
pub fn plates_per_side(total_kg: f64, plate_sizes_kg: &[f64]) -> PlateLoad {
    let mut sizes: Vec<f64> = plate_sizes_kg
        .iter()
        .copied()
        .filter(|s| *s > EPS)
        .collect();
    sizes.sort_by(|a, b| b.total_cmp(a));
    let mut left = (total_kg / 2.0).max(0.0);
    let mut per_side_kg = vec![];
    for size in sizes {
        while left + EPS >= size {
            per_side_kg.push(size);
            left -= size;
        }
    }
    PlateLoad {
        per_side_kg,
        missing_kg: if left < EPS { 0.0 } else { left * 2.0 },
    }
}

/// Up to three lighter sets (40, 60 and 80 % of the working weight for 10, 6
/// and 3 reps), rounded down to a step that exists. Steps that round to the
/// same weight are merged; light working weights need no warm-up.
pub fn warmup_sets(working_kg: f64, load: &LoadConfig) -> Vec<WarmupSet> {
    if load.load_type == LoadType::Cardio {
        return vec![];
    }
    let mut out: Vec<WarmupSet> = vec![];
    for (share, reps) in [(0.4, 10), (0.6, 6), (0.8, 3)] {
        let weight_kg = step_below(working_kg * share, load);
        let is_new = out.last().is_none_or(|w| weight_kg > w.weight_kg + EPS);
        if weight_kg > EPS && weight_kg < working_kg - EPS && is_new {
            out.push(WarmupSet { weight_kg, reps });
        }
    }
    out
}

/// The heaviest existing weight not above `kg` (0 when there is none).
fn step_below(kg: f64, load: &LoadConfig) -> f64 {
    if load.load_type == LoadType::Dumbbell {
        return load
            .dumbbell_weights_kg
            .iter()
            .copied()
            .filter(|w| *w <= kg + EPS)
            .fold(0.0, f64::max);
    }
    if load.increment_kg <= EPS {
        return kg;
    }
    ((kg + EPS) / load.increment_kg).floor() * load.increment_kg
}

#[cfg(test)]
mod tests {
    use super::*;

    const PLATES: [f64; 6] = [2.5, 5.0, 10.0, 15.0, 20.0, 25.0];

    fn load(load_type: LoadType) -> LoadConfig {
        LoadConfig {
            load_type,
            increment_kg: 5.0,
            dumbbell_weights_kg: vec![2.5, 5.0, 7.5, 10.0, 12.5, 15.0, 20.0],
        }
    }

    #[test]
    fn splits_the_weight_over_both_sides() {
        assert_eq!(plates_per_side(60.0, &PLATES).per_side_kg, vec![25.0, 5.0]);
        assert_eq!(
            plates_per_side(105.0, &PLATES).per_side_kg,
            vec![25.0, 25.0, 2.5]
        );
        assert!(plates_per_side(0.0, &PLATES).per_side_kg.is_empty());
    }

    #[test]
    fn reports_what_is_missing() {
        let result = plates_per_side(42.0, &PLATES);
        assert_eq!(result.per_side_kg, vec![20.0]);
        assert!((result.missing_kg - 2.0).abs() < 1e-9);
        assert_eq!(plates_per_side(40.0, &[]).missing_kg, 40.0);
    }

    #[test]
    fn warms_up_in_existing_steps() {
        let sets = warmup_sets(60.0, &load(LoadType::Selectorized));
        let summary: Vec<(f64, u32)> = sets.iter().map(|s| (s.weight_kg, s.reps)).collect();
        assert_eq!(summary, vec![(20.0, 10), (35.0, 6), (45.0, 3)]);
        let sets = warmup_sets(20.0, &load(LoadType::Dumbbell));
        let summary: Vec<(f64, u32)> = sets.iter().map(|s| (s.weight_kg, s.reps)).collect();
        assert_eq!(summary, vec![(7.5, 10), (10.0, 6), (15.0, 3)]);
    }

    #[test]
    fn light_weights_and_cardio_need_no_warmup() {
        assert!(warmup_sets(5.0, &load(LoadType::Selectorized)).is_empty());
        assert_eq!(warmup_sets(10.0, &load(LoadType::Selectorized)).len(), 1);
        assert!(warmup_sets(50.0, &load(LoadType::Cardio)).is_empty());
    }
}
