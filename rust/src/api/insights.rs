//! Progress screen and gym-floor helpers (spec section 6).

use super::model::{
    Badge, Consistency, DateError, ExerciseMuscles, LoadConfig, MuscleLoad, OverloadEntry,
    PersonalRecord, PlateLoad, RecordKind, SessionComparison, SessionRecord, SetRecord, WarmupSet,
};

/// Work of the last 7 days and estimated recovery, one entry per muscle.
#[flutter_rust_bridge::frb(sync)]
pub fn muscle_report(
    sets: Vec<SetRecord>,
    exercises: Vec<ExerciseMuscles>,
    today: String,
) -> Result<Vec<MuscleLoad>, DateError> {
    crate::muscles::muscle_report(&sets, &exercises, &today)
}

/// Mean recovery (0..1) of the muscles a training day targets.
#[flutter_rust_bridge::frb(sync)]
pub fn day_readiness(loads: Vec<MuscleLoad>, day: Vec<ExerciseMuscles>) -> f64 {
    crate::muscles::day_readiness(&loads, &day)
}

/// Every personal record, newest first.
pub fn personal_records(sets: Vec<SetRecord>) -> Result<Vec<PersonalRecord>, DateError> {
    crate::records::personal_records(&sets)
}

/// Current and heaviest weight per exercise, and whether the last set of a
/// session went above its first. Latest trained first.
pub fn overload_report(sets: Vec<SetRecord>) -> Result<Vec<OverloadEntry>, DateError> {
    crate::records::overload_report(&sets)
}

/// Whether a set beats the best values so far (live, while logging).
#[flutter_rust_bridge::frb(sync)]
pub fn check_record(
    best_weight_kg: Option<f64>,
    best_e1rm_kg: Option<f64>,
    weight_kg: f64,
    reps: u32,
) -> Option<RecordKind> {
    crate::records::check_record(best_weight_kg, best_e1rm_kg, weight_kg, reps)
}

/// A session against the previous one of the same day type.
#[flutter_rust_bridge::frb(sync)]
pub fn compare_sessions(current: Vec<SetRecord>, previous: Vec<SetRecord>) -> SessionComparison {
    crate::records::compare_sessions(&current, &previous)
}

/// "about 3 grand pianos", empty for a very small volume.
#[flutter_rust_bridge::frb(sync)]
pub fn volume_picture(volume_kg: f64) -> String {
    crate::records::volume_picture(volume_kg)
}

/// Weekly streak against the user's own goal.
#[flutter_rust_bridge::frb(sync)]
pub fn consistency(
    dates: Vec<String>,
    weekly_goal: u32,
    today: String,
) -> Result<Consistency, DateError> {
    crate::habits::consistency(&dates, weekly_goal, &today)
}

/// All milestones with their progress.
pub fn badges(
    sessions: Vec<SessionRecord>,
    sets: Vec<SetRecord>,
    weekly_goal: u32,
) -> Result<Vec<Badge>, DateError> {
    crate::habits::badges(&sessions, &sets, weekly_goal)
}

/// Plates for each side of a plate-loaded machine.
#[flutter_rust_bridge::frb(sync)]
pub fn plates_per_side(total_kg: f64, plate_sizes_kg: Vec<f64>) -> PlateLoad {
    crate::gear::plates_per_side(total_kg, &plate_sizes_kg)
}

/// Lighter sets before the working sets.
#[flutter_rust_bridge::frb(sync)]
pub fn warmup_sets(working_kg: f64, load: LoadConfig) -> Vec<WarmupSet> {
    crate::gear::warmup_sets(working_kg, &load)
}
