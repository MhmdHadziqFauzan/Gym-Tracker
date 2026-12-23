//! Progression API (spec section 6).

use super::model::{DateError, ExerciseKind, LoadConfig, SetResult, Suggestion, Target};

/// Suggestion for the next session from the previous session's sets.
#[flutter_rust_bridge::frb(sync)]
pub fn suggest_next(
    target: Target,
    last_session: Vec<SetResult>,
    load: LoadConfig,
    week_in_cycle: u32,
) -> Suggestion {
    crate::progression::suggest_next(target, &last_session, &load, week_in_cycle)
}

/// The next heavier weight step (never less than `current_kg`).
#[flutter_rust_bridge::frb(sync)]
pub fn next_weight(current_kg: f64, load: LoadConfig) -> f64 {
    crate::progression::next_weight(current_kg, &load)
}

/// Week 1..=6 of the deload cycle. Dates are `YYYY-MM-DD`.
#[flutter_rust_bridge::frb(sync)]
pub fn week_in_cycle(cycle_start: String, today: String) -> Result<u32, DateError> {
    crate::progression::week_in_cycle(&cycle_start, &today)
}

/// Default rest between sets, in seconds.
#[flutter_rust_bridge::frb(sync)]
pub fn default_rest_seconds(kind: ExerciseKind) -> u32 {
    crate::progression::default_rest_seconds(kind)
}
