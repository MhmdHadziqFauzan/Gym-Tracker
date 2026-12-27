//! Order rules for the session picker. The user picks the next equipment
//! (a machine may be taken by someone else), but the session must still open
//! with heavy compound work while fresh. Pure functions.

use std::collections::HashSet;

use crate::api::model::{
    ChoiceStatus, EquipmentChoice, ExerciseChoice, ExerciseKind, PlanItem, SessionChoices,
};

/// How many compound exercises open every session (fewer if the day has
/// fewer compounds).
pub const OPENING_COMPOUNDS: usize = 2;

/// Minimum number of cards in the start slider (owner, 2026-12-23).
pub const START_OPTIONS: usize = 3;

/// Rules:
/// 1. Cardio items are left out (the treadmill has its own step at the end).
/// 2. Until `min(OPENING_COMPOUNDS, compounds in the plan that were not
///    skipped)` compound exercises are done, only compound exercises are
///    available. This also applies to the exercise choice on one equipment.
///    Skipping a compound (machine taken) shrinks the opening instead of
///    blocking the session.
/// 3. After that every remaining exercise is available.
/// 4. The first available exercise in program order is recommended, and so
///    is its equipment.
/// 5. An equipment is done when all its exercises are done or skipped
///    (skipped when all of them were skipped), and locked when none of its
///    remaining exercises is allowed.
/// 6. `start_equipment`: the allowed equipment (recommended first), topped up
///    with locked equipment in program order to `START_OPTIONS` cards.
///
/// A code in both lists counts as done.
pub fn session_choices(
    plan: &[PlanItem],
    done_codes: &[String],
    skipped_codes: &[String],
) -> SessionChoices {
    let done: HashSet<&str> = done_codes.iter().map(String::as_str).collect();
    let skipped: HashSet<&str> = skipped_codes
        .iter()
        .map(String::as_str)
        .filter(|c| !done.contains(c))
        .collect();

    // Program order, without cardio and without repeated codes.
    let mut seen = HashSet::new();
    let items: Vec<&PlanItem> = plan
        .iter()
        .filter(|p| p.kind != ExerciseKind::Cardio)
        .filter(|p| seen.insert(p.exercise_code.as_str()))
        .collect();

    let is_done = |p: &PlanItem| done.contains(p.exercise_code.as_str());
    let is_skipped = |p: &PlanItem| skipped.contains(p.exercise_code.as_str());
    let is_open = |p: &PlanItem| !is_done(p) && !is_skipped(p);
    let compounds = items
        .iter()
        .filter(|p| p.kind == ExerciseKind::Compound && !is_skipped(p))
        .count();
    let compounds_done = items
        .iter()
        .filter(|p| p.kind == ExerciseKind::Compound && is_done(p))
        .count();
    let opening_left = OPENING_COMPOUNDS
        .min(compounds)
        .saturating_sub(compounds_done);
    let allowed = |p: &PlanItem| opening_left == 0 || p.kind == ExerciseKind::Compound;

    let recommended = items
        .iter()
        .find(|p| is_open(p) && allowed(p))
        .map(|p| p.exercise_code.as_str());

    let mut equipment: Vec<EquipmentChoice> = Vec::new();
    for p in &items {
        let status = if is_done(p) {
            ChoiceStatus::Done
        } else if is_skipped(p) {
            ChoiceStatus::Skipped
        } else if recommended == Some(p.exercise_code.as_str()) {
            ChoiceStatus::Recommended
        } else if allowed(p) {
            ChoiceStatus::Available
        } else {
            ChoiceStatus::Locked
        };
        let choice = ExerciseChoice {
            exercise_code: p.exercise_code.clone(),
            status,
        };
        match equipment
            .iter_mut()
            .find(|e| e.equipment_id == p.equipment_id)
        {
            Some(e) => e.exercises.push(choice),
            None => equipment.push(EquipmentChoice {
                equipment_id: p.equipment_id.clone(),
                status: ChoiceStatus::Done,
                exercises: vec![choice],
            }),
        }
    }
    for e in &mut equipment {
        e.status = equipment_status(&e.exercises);
    }

    let remaining = items.iter().filter(|p| is_open(p)).count();
    let hint = if remaining == 0 {
        "All exercises done".to_string()
    } else if opening_left > 0 && compounds_done == 0 {
        format!(
            "Start with {opening_left} compound {} while you are fresh",
            if opening_left == 1 {
                "exercise"
            } else {
                "exercises"
            }
        )
    } else if opening_left > 0 {
        format!(
            "{opening_left} more compound {} before isolation",
            if opening_left == 1 {
                "exercise"
            } else {
                "exercises"
            }
        )
    } else {
        "Any order now, pick a free machine".to_string()
    };

    SessionChoices {
        start_equipment: start_equipment(&equipment),
        equipment,
        opening_left: opening_left as u32,
        hint,
    }
}

fn start_equipment(equipment: &[EquipmentChoice]) -> Vec<String> {
    let with = |status: ChoiceStatus| {
        equipment
            .iter()
            .filter(move |e| e.status == status)
            .map(|e| e.equipment_id.clone())
    };
    let mut ids: Vec<String> = with(ChoiceStatus::Recommended)
        .chain(with(ChoiceStatus::Available))
        .collect();
    let missing = START_OPTIONS.saturating_sub(ids.len());
    ids.extend(with(ChoiceStatus::Locked).take(missing));
    ids
}

fn equipment_status(exercises: &[ExerciseChoice]) -> ChoiceStatus {
    let has = |s| exercises.iter().any(|e| e.status == s);
    if has(ChoiceStatus::Recommended) {
        ChoiceStatus::Recommended
    } else if has(ChoiceStatus::Available) {
        ChoiceStatus::Available
    } else if has(ChoiceStatus::Locked) {
        ChoiceStatus::Locked
    } else if has(ChoiceStatus::Done) {
        ChoiceStatus::Done
    } else {
        ChoiceStatus::Skipped
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use ExerciseKind::{Cardio, Compound, Core, Isolation};

    fn item(code: &str, equipment: &str, kind: ExerciseKind) -> PlanItem {
        PlanItem {
            exercise_code: code.into(),
            equipment_id: equipment.into(),
            kind,
        }
    }

    /// Friday, Pull B: three exercises on the cable station, one compound.
    fn pull_b() -> Vec<PlanItem> {
        vec![
            item("003", "E01", Compound),
            item("007", "E02", Compound),
            item("035", "E07", Isolation),
            item("017", "E02", Isolation),
            item("018", "E02", Isolation),
        ]
    }

    fn done(codes: &[&str]) -> Vec<String> {
        codes.iter().map(|c| c.to_string()).collect()
    }

    fn status_of(choices: &SessionChoices, code: &str) -> ChoiceStatus {
        choices
            .equipment
            .iter()
            .flat_map(|e| &e.exercises)
            .find(|x| x.exercise_code == code)
            .unwrap()
            .status
    }

    fn equipment_of(choices: &SessionChoices, id: &str) -> ChoiceStatus {
        choices
            .equipment
            .iter()
            .find(|e| e.equipment_id == id)
            .unwrap()
            .status
    }

    #[test]
    fn groups_by_equipment_in_order_of_first_use() {
        let c = session_choices(&pull_b(), &[], &[]);
        let ids: Vec<&str> = c
            .equipment
            .iter()
            .map(|e| e.equipment_id.as_str())
            .collect();
        assert_eq!(ids, ["E01", "E02", "E07"]);
        let cable: Vec<&str> = c.equipment[1]
            .exercises
            .iter()
            .map(|x| x.exercise_code.as_str())
            .collect();
        assert_eq!(cable, ["007", "017", "018"]);
    }

    #[test]
    fn opening_allows_only_compounds_also_within_one_equipment() {
        let c = session_choices(&pull_b(), &[], &[]);
        assert_eq!(c.opening_left, 2);
        assert_eq!(status_of(&c, "003"), ChoiceStatus::Recommended);
        assert_eq!(status_of(&c, "007"), ChoiceStatus::Available);
        assert_eq!(status_of(&c, "017"), ChoiceStatus::Locked);
        assert_eq!(status_of(&c, "018"), ChoiceStatus::Locked);
        assert_eq!(equipment_of(&c, "E01"), ChoiceStatus::Recommended);
        assert_eq!(equipment_of(&c, "E02"), ChoiceStatus::Available);
        assert_eq!(equipment_of(&c, "E07"), ChoiceStatus::Locked);
        assert_eq!(
            c.hint,
            "Start with 2 compound exercises while you are fresh"
        );
    }

    #[test]
    fn the_compounds_may_be_done_in_any_order() {
        // The lat pulldown is taken: start on the cable station instead.
        let c = session_choices(&pull_b(), &done(&["007"]), &[]);
        assert_eq!(c.opening_left, 1);
        assert_eq!(status_of(&c, "003"), ChoiceStatus::Recommended);
        assert_eq!(status_of(&c, "017"), ChoiceStatus::Locked);
        assert_eq!(equipment_of(&c, "E02"), ChoiceStatus::Locked);
        assert_eq!(c.hint, "1 more compound exercise before isolation");
    }

    #[test]
    fn everything_opens_after_the_opening() {
        let c = session_choices(&pull_b(), &done(&["003", "007"]), &[]);
        assert_eq!(c.opening_left, 0);
        assert_eq!(equipment_of(&c, "E01"), ChoiceStatus::Done);
        assert_eq!(status_of(&c, "035"), ChoiceStatus::Recommended);
        assert_eq!(status_of(&c, "017"), ChoiceStatus::Available);
        assert_eq!(equipment_of(&c, "E02"), ChoiceStatus::Available);
        assert_eq!(c.hint, "Any order now, pick a free machine");
    }

    #[test]
    fn a_day_with_one_compound_opens_with_one() {
        let plan = vec![
            item("031", "E06", Compound),
            item("035", "E07", Isolation),
            item("021", "E02", Core),
        ];
        let c = session_choices(&plan, &[], &[]);
        assert_eq!(c.opening_left, 1);
        let c = session_choices(&plan, &done(&["031"]), &[]);
        assert_eq!(c.opening_left, 0);
        assert_eq!(status_of(&c, "021"), ChoiceStatus::Available);
    }

    #[test]
    fn a_day_without_compounds_has_no_opening() {
        let plan = vec![item("034", "E07", Isolation), item("013", "E02", Isolation)];
        let c = session_choices(&plan, &[], &[]);
        assert_eq!(c.opening_left, 0);
        assert_eq!(status_of(&c, "034"), ChoiceStatus::Recommended);
        assert_eq!(status_of(&c, "013"), ChoiceStatus::Available);
    }

    #[test]
    fn cardio_and_repeated_codes_are_left_out() {
        let plan = vec![
            item("061", "E14", Cardio),
            item("022", "E03", Compound),
            item("022", "E03", Compound),
        ];
        let c = session_choices(&plan, &[], &[]);
        assert_eq!(c.equipment.len(), 1);
        assert_eq!(c.equipment[0].exercises.len(), 1);
        assert_eq!(c.opening_left, 1);
    }

    #[test]
    fn all_done() {
        let c = session_choices(&pull_b(), &done(&["003", "007", "035", "017", "018"]), &[]);
        assert!(c.equipment.iter().all(|e| e.status == ChoiceStatus::Done));
        assert_eq!(c.hint, "All exercises done");
    }

    #[test]
    fn empty_plan() {
        let c = session_choices(&[], &[], &[]);
        assert!(c.equipment.is_empty());
        assert_eq!(c.opening_left, 0);
        assert_eq!(c.hint, "All exercises done");
    }

    #[test]
    fn unknown_done_codes_are_ignored() {
        let c = session_choices(&pull_b(), &done(&["999"]), &[]);
        assert_eq!(c.opening_left, 2);
    }

    #[test]
    fn skipped_exercises_count_as_finished() {
        let c = session_choices(&pull_b(), &done(&["003"]), &done(&["007"]));
        // Both compounds are resolved, so the opening is over.
        assert_eq!(c.opening_left, 0);
        assert_eq!(status_of(&c, "007"), ChoiceStatus::Skipped);
        assert_eq!(status_of(&c, "017"), ChoiceStatus::Available);
        assert_eq!(equipment_of(&c, "E02"), ChoiceStatus::Available);
    }

    #[test]
    fn skipping_a_compound_shrinks_the_opening() {
        let c = session_choices(&pull_b(), &[], &done(&["003"]));
        assert_eq!(c.opening_left, 1);
        assert_eq!(status_of(&c, "007"), ChoiceStatus::Recommended);
        assert_eq!(equipment_of(&c, "E01"), ChoiceStatus::Skipped);
        assert_eq!(status_of(&c, "035"), ChoiceStatus::Locked);
    }

    #[test]
    fn equipment_with_done_and_skipped_is_done() {
        let c = session_choices(&pull_b(), &done(&["003", "007", "017"]), &done(&["018"]));
        assert_eq!(equipment_of(&c, "E02"), ChoiceStatus::Done);
    }

    #[test]
    fn everything_skipped() {
        let all = done(&["003", "007", "035", "017", "018"]);
        let c = session_choices(&pull_b(), &[], &all);
        assert!(c
            .equipment
            .iter()
            .all(|e| e.status == ChoiceStatus::Skipped));
        assert_eq!(c.hint, "All exercises done");
        assert!(c.start_equipment.is_empty());
    }

    #[test]
    fn done_wins_over_skipped() {
        let c = session_choices(&pull_b(), &done(&["003"]), &done(&["003"]));
        assert_eq!(status_of(&c, "003"), ChoiceStatus::Done);
    }

    #[test]
    fn start_slider_has_three_cards_topped_up_with_locked() {
        // Pull B: two compound machines are allowed, the third card is locked.
        let c = session_choices(&pull_b(), &[], &[]);
        assert_eq!(c.start_equipment, ["E01", "E02", "E07"]);
    }

    #[test]
    fn start_slider_puts_the_recommended_equipment_first() {
        let plan = vec![
            item("034", "E07", Isolation),
            item("013", "E02", Isolation),
            item("025", "E04", Compound),
            item("028", "E05", Compound),
            item("044", "E09", Compound),
        ];
        let c = session_choices(&plan, &[], &[]);
        assert_eq!(c.start_equipment, ["E04", "E05", "E09"]);
    }

    #[test]
    fn start_slider_lists_every_allowed_equipment() {
        let plan = vec![
            item("034", "E07", Isolation),
            item("013", "E02", Isolation),
            item("035", "E08", Isolation),
            item("037", "E10", Isolation),
        ];
        let c = session_choices(&plan, &[], &[]);
        assert_eq!(c.start_equipment, ["E07", "E02", "E08", "E10"]);
    }
}
