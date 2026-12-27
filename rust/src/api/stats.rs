//! Statistics API for the progress charts (spec sections 6 and 7.4).

use super::model::{
    DateError, ExerciseStats, SessionRecord, SetRecord, WeekSummary, WeightEntry, WeightTrend,
};

/// Estimated one-rep max (Epley).
#[flutter_rust_bridge::frb(sync)]
pub fn estimate_1rm(weight_kg: f64, reps: u32) -> f64 {
    crate::stats::estimate_1rm(weight_kg, reps)
}

/// Heaviest weight and best e1RM per date for one exercise.
pub fn exercise_stats(sets: Vec<SetRecord>) -> Result<ExerciseStats, DateError> {
    crate::stats::exercise_stats(&sets)
}

/// Sessions and volume per week, empty weeks filled with zeros.
pub fn weekly_summary(
    sessions: Vec<SessionRecord>,
    sets: Vec<SetRecord>,
) -> Result<Vec<WeekSummary>, DateError> {
    crate::stats::weekly_summary(&sessions, &sets)
}

/// Body-weight trend: points with a 7-day average, latest entry and changes.
#[flutter_rust_bridge::frb(sync)]
pub fn weight_trend(entries: Vec<WeightEntry>) -> Result<WeightTrend, DateError> {
    crate::weight::weight_trend(&entries)
}
