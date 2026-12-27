//! Which day type to train next (owner, 2026-12-24). The user picks Push,
//! Pull, Leg or Full Body each session; the app only recommends one. Pure
//! functions.

use crate::api::model::{DayPick, DaySuggestion, DayType};

/// Rotation after each day type: Push → Pull → Leg → Full Body → Push ...
/// (owner, 2026-12-24).
pub fn next_in_rotation(last: DayType) -> DayType {
    match last {
        DayType::Push => DayType::Pull,
        DayType::Pull => DayType::Leg,
        DayType::Leg => DayType::FullBody,
        DayType::FullBody => DayType::Push,
    }
}

/// Display label, e.g. "Push B", "Leg Day" or "Full Body".
pub fn label(day_type: DayType, variant: &str) -> String {
    let name = match day_type {
        DayType::FullBody => "Full Body",
        DayType::Push => "Push",
        DayType::Pull => "Pull",
        DayType::Leg => "Leg Day",
    };
    if variant.is_empty() {
        name.to_owned()
    } else {
        format!("{name} {variant}")
    }
}

/// Rules:
/// 1. No history: Push A.
/// 2. Otherwise the type after the newest session in the rotation
///    Push → Pull → Leg → Full Body.
/// 3. Push and Pull alternate A → B → A, from the newest session of that
///    type (A when there is none). Leg and Full Body have no variant.
///
/// `history` is newest first.
pub fn suggest_day(history: &[DayPick]) -> DaySuggestion {
    let push_variant = next_variant(history, DayType::Push);
    let pull_variant = next_variant(history, DayType::Pull);
    let variant_of = |t: DayType| match t {
        DayType::Push => push_variant.clone(),
        DayType::Pull => pull_variant.clone(),
        DayType::Leg | DayType::FullBody => String::new(),
    };

    let (day_type, reason) = match history.first() {
        None => (
            DayType::Push,
            "No workouts logged yet, start with Push.".to_owned(),
        ),
        Some(last) => {
            let next = next_in_rotation(last.day_type);
            (
                next,
                format!(
                    "Last workout was {}, so {} is up next.",
                    label(last.day_type, &last.variant),
                    label(next, &variant_of(next))
                ),
            )
        }
    };

    DaySuggestion {
        day_type,
        variant: variant_of(day_type),
        push_variant,
        pull_variant,
        reason,
    }
}

fn next_variant(history: &[DayPick], day_type: DayType) -> String {
    let last = history
        .iter()
        .find(|p| p.day_type == day_type)
        .map(|p| p.variant.as_str());
    match last {
        Some("A") => "B",
        _ => "A",
    }
    .to_owned()
}

#[cfg(test)]
mod tests {
    use super::*;
    use DayType::{FullBody, Leg, Pull, Push};

    fn pick(day_type: DayType, variant: &str) -> DayPick {
        DayPick {
            day_type,
            variant: variant.into(),
        }
    }

    #[test]
    fn starts_with_push_a() {
        let s = suggest_day(&[]);
        assert_eq!(s.day_type, Push);
        assert_eq!(s.variant, "A");
        assert_eq!(
            (s.push_variant.as_str(), s.pull_variant.as_str()),
            ("A", "A")
        );
        assert_eq!(s.reason, "No workouts logged yet, start with Push.");
    }

    #[test]
    fn rotation_push_pull_leg_full_body() {
        assert_eq!(suggest_day(&[pick(Push, "A")]).day_type, Pull);
        assert_eq!(suggest_day(&[pick(Pull, "A")]).day_type, Leg);
        assert_eq!(suggest_day(&[pick(Leg, "")]).day_type, FullBody);
        assert_eq!(suggest_day(&[pick(FullBody, "")]).day_type, Push);
    }

    #[test]
    fn leg_day_has_no_variant() {
        let s = suggest_day(&[pick(Pull, "B"), pick(Push, "B")]);
        assert_eq!(s.day_type, Leg);
        assert_eq!(s.variant, "");
        assert_eq!(s.push_variant, "A");
        assert_eq!(s.pull_variant, "A");
        assert_eq!(s.reason, "Last workout was Pull B, so Leg Day is up next.");
    }

    #[test]
    fn variants_alternate_per_type() {
        // Newest first: Full Body, Pull A, Push A, Full Body, Pull B, Push B.
        let history = [
            pick(FullBody, ""),
            pick(Pull, "A"),
            pick(Push, "A"),
            pick(FullBody, ""),
            pick(Pull, "B"),
            pick(Push, "B"),
        ];
        let s = suggest_day(&history);
        assert_eq!(s.day_type, Push);
        assert_eq!(s.variant, "B");
        assert_eq!(s.push_variant, "B");
        assert_eq!(s.pull_variant, "B");
        assert_eq!(
            s.reason,
            "Last workout was Full Body, so Push B is up next."
        );
    }

    #[test]
    fn full_body_has_no_variant() {
        let s = suggest_day(&[pick(Leg, ""), pick(Pull, "B"), pick(Push, "B")]);
        assert_eq!(s.day_type, FullBody);
        assert_eq!(s.variant, "");
        assert_eq!(s.push_variant, "A");
        assert_eq!(s.pull_variant, "A");
        assert_eq!(
            s.reason,
            "Last workout was Leg Day, so Full Body is up next."
        );
    }

    #[test]
    fn a_choice_off_the_rotation_restarts_it() {
        // The user did Pull twice in a row; the rotation follows the newest.
        let s = suggest_day(&[pick(Pull, "B"), pick(Pull, "A"), pick(Push, "A")]);
        assert_eq!(s.day_type, Leg);
        assert_eq!(s.pull_variant, "A");
    }

    #[test]
    fn unknown_variant_falls_back_to_a() {
        assert_eq!(suggest_day(&[pick(Push, "")]).push_variant, "A");
        assert_eq!(suggest_day(&[pick(Push, "C")]).push_variant, "A");
    }
}
