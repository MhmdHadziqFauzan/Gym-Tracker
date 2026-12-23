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

/// Rules:
/// 1. Cardio items are left out (the treadmill has its own step at the end).
/// 2. Until `min(OPENING_COMPOUNDS, compounds in the plan)` compound
///    exercises are done, only compound exercises are available. This also
///    applies to the exercise choice on one equipment.
/// 3. After that every remaining exercise is available.
/// 4. The first available exercise in program order is recommended, and so
///    is its equipment.
/// 5. An equipment is done when all its exercises are done, and locked when
///    none of its remaining exercises is allowed.
pub fn session_choices(plan: &[PlanItem], done_codes: &[String]) -> SessionChoices {
    let done: HashSet<&str> = done_codes.iter().map(String::as_str).collect();

    // Program order, without cardio and without repeated codes.
    let mut seen = HashSet::new();
    let items: Vec<&PlanItem> = plan
        .iter()
        .filter(|p| p.kind != ExerciseKind::Cardio)
        .filter(|p| seen.insert(p.exercise_code.as_str()))
        .collect();

    let is_done = |p: &PlanItem| done.contains(p.exercise_code.as_str());
    let compounds = items
        .iter()
        .filter(|p| p.kind == ExerciseKind::Compound)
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
        .find(|p| !is_done(p) && allowed(p))
        .map(|p| p.exercise_code.as_str());

    let mut equipment: Vec<EquipmentChoice> = Vec::new();
    for p in &items {
        let status = if is_done(p) {
            ChoiceStatus::Done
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

    let remaining = items.iter().filter(|p| !is_done(p)).count();
    let hint = if remaining == 0 {
        "Semua gerakan selesai".to_string()
    } else if opening_left > 0 && compounds_done == 0 {
        format!("Mulai dengan {opening_left} gerakan compound selagi tenaga penuh")
    } else if opening_left > 0 {
        format!("{opening_left} gerakan compound lagi sebelum isolasi")
    } else {
        "Urutan bebas, pilih alat yang kosong".to_string()
    };

    SessionChoices {
        equipment,
        opening_left: opening_left as u32,
        hint,
    }
}

fn equipment_status(exercises: &[ExerciseChoice]) -> ChoiceStatus {
    let has = |s| exercises.iter().any(|e| e.status == s);
    if has(ChoiceStatus::Recommended) {
        ChoiceStatus::Recommended
    } else if has(ChoiceStatus::Available) {
        ChoiceStatus::Available
    } else if has(ChoiceStatus::Locked) {
        ChoiceStatus::Locked
    } else {
        ChoiceStatus::Done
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
        let c = session_choices(&pull_b(), &[]);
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
        let c = session_choices(&pull_b(), &[]);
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
            "Mulai dengan 2 gerakan compound selagi tenaga penuh"
        );
    }

    #[test]
    fn the_compounds_may_be_done_in_any_order() {
        // The lat pulldown is taken: start on the cable station instead.
        let c = session_choices(&pull_b(), &done(&["007"]));
        assert_eq!(c.opening_left, 1);
        assert_eq!(status_of(&c, "003"), ChoiceStatus::Recommended);
        assert_eq!(status_of(&c, "017"), ChoiceStatus::Locked);
        assert_eq!(equipment_of(&c, "E02"), ChoiceStatus::Locked);
        assert_eq!(c.hint, "1 gerakan compound lagi sebelum isolasi");
    }

    #[test]
    fn everything_opens_after_the_opening() {
        let c = session_choices(&pull_b(), &done(&["003", "007"]));
        assert_eq!(c.opening_left, 0);
        assert_eq!(equipment_of(&c, "E01"), ChoiceStatus::Done);
        assert_eq!(status_of(&c, "035"), ChoiceStatus::Recommended);
        assert_eq!(status_of(&c, "017"), ChoiceStatus::Available);
        assert_eq!(equipment_of(&c, "E02"), ChoiceStatus::Available);
        assert_eq!(c.hint, "Urutan bebas, pilih alat yang kosong");
    }

    #[test]
    fn a_day_with_one_compound_opens_with_one() {
        let plan = vec![
            item("031", "E06", Compound),
            item("035", "E07", Isolation),
            item("021", "E02", Core),
        ];
        let c = session_choices(&plan, &[]);
        assert_eq!(c.opening_left, 1);
        let c = session_choices(&plan, &done(&["031"]));
        assert_eq!(c.opening_left, 0);
        assert_eq!(status_of(&c, "021"), ChoiceStatus::Available);
    }

    #[test]
    fn a_day_without_compounds_has_no_opening() {
        let plan = vec![item("034", "E07", Isolation), item("013", "E02", Isolation)];
        let c = session_choices(&plan, &[]);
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
        let c = session_choices(&plan, &[]);
        assert_eq!(c.equipment.len(), 1);
        assert_eq!(c.equipment[0].exercises.len(), 1);
        assert_eq!(c.opening_left, 1);
    }

    #[test]
    fn all_done() {
        let c = session_choices(&pull_b(), &done(&["003", "007", "035", "017", "018"]));
        assert!(c.equipment.iter().all(|e| e.status == ChoiceStatus::Done));
        assert_eq!(c.hint, "Semua gerakan selesai");
    }

    #[test]
    fn empty_plan() {
        let c = session_choices(&[], &[]);
        assert!(c.equipment.is_empty());
        assert_eq!(c.opening_left, 0);
        assert_eq!(c.hint, "Semua gerakan selesai");
    }

    #[test]
    fn unknown_done_codes_are_ignored() {
        let c = session_choices(&pull_b(), &done(&["999"]));
        assert_eq!(c.opening_left, 2);
    }
}
