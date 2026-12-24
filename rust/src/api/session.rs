//! Session picker and day-type API.

use super::model::{DayPick, DaySuggestion, PlanItem, SessionChoices};

/// Which equipment and exercises may be picked next, given today's plan and
/// the exercise codes already logged or skipped in this session.
#[flutter_rust_bridge::frb(sync)]
pub fn session_choices(
    plan: Vec<PlanItem>,
    done_codes: Vec<String>,
    skipped_codes: Vec<String>,
) -> SessionChoices {
    crate::session::session_choices(&plan, &done_codes, &skipped_codes)
}

/// Which day type to train next, from earlier sessions (newest first).
#[flutter_rust_bridge::frb(sync)]
pub fn suggest_day(history: Vec<DayPick>) -> DaySuggestion {
    crate::day_plan::suggest_day(&history)
}
