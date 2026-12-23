//! Session picker API.

use super::model::{PlanItem, SessionChoices};

/// Which equipment and exercises may be picked next, given today's plan and
/// the exercise codes already logged in this session.
#[flutter_rust_bridge::frb(sync)]
pub fn session_choices(plan: Vec<PlanItem>, done_codes: Vec<String>) -> SessionChoices {
    crate::session::session_choices(&plan, &done_codes)
}
