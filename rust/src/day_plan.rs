//! Which day type to train next (owner, 2026-12-24). The user picks Full
//! Body, Push or Pull each session; the app only recommends one. Pure
//! functions.

use crate::api::model::{DayPick, DaySuggestion, DayType};

/// Rotation after each day type: Push → Pull → Full Body → Push → ...
pub fn next_in_rotation(last: DayType) -> DayType {
    match last {
        DayType::Push => DayType::Pull,
        DayType::Pull => DayType::FullBody,
        DayType::FullBody => DayType::Push,
    }
}

/// Indonesian label, e.g. "Push B" or "Full Body".
pub fn label(day_type: DayType, variant: &str) -> String {
    let name = match day_type {
        DayType::FullBody => "Full Body",
        DayType::Push => "Push",
        DayType::Pull => "Pull",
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
///    Push → Pull → Full Body.
/// 3. Push and Pull alternate A → B → A, from the newest session of that
///    type (A when there is none). Full Body has no variant.
///
/// `history` is newest first.
pub fn suggest_day(history: &[DayPick]) -> DaySuggestion {
    let push_variant = next_variant(history, DayType::Push);
    let pull_variant = next_variant(history, DayType::Pull);
    let variant_of = |t: DayType| match t {
        DayType::Push => push_variant.clone(),
        DayType::Pull => pull_variant.clone(),
        DayType::FullBody => String::new(),
    };

    let (day_type, reason) = match history.first() {
        None => (
            DayType::Push,
            "Belum ada latihan tercatat, mulai dari Push.".to_owned(),
        ),
        Some(last) => {
            let next = next_in_rotation(last.day_type);
            (
                next,
                format!(
                    "Latihan terakhir {}, jadi giliran {}.",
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
    use DayType::{FullBody, Pull, Push};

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
        assert_eq!(s.reason, "Belum ada latihan tercatat, mulai dari Push.");
    }

    #[test]
    fn rotation_push_pull_full_body() {
        assert_eq!(suggest_day(&[pick(Push, "A")]).day_type, Pull);
        assert_eq!(suggest_day(&[pick(Pull, "A")]).day_type, FullBody);
        assert_eq!(suggest_day(&[pick(FullBody, "")]).day_type, Push);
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
        assert_eq!(s.reason, "Latihan terakhir Full Body, jadi giliran Push B.");
    }

    #[test]
    fn full_body_has_no_variant() {
        let s = suggest_day(&[pick(Pull, "B"), pick(Push, "B")]);
        assert_eq!(s.day_type, FullBody);
        assert_eq!(s.variant, "");
        assert_eq!(s.push_variant, "A");
        assert_eq!(s.pull_variant, "A");
        assert_eq!(s.reason, "Latihan terakhir Pull B, jadi giliran Full Body.");
    }

    #[test]
    fn a_choice_off_the_rotation_restarts_it() {
        // The user did Pull twice in a row; the rotation follows the newest.
        let s = suggest_day(&[pick(Pull, "B"), pick(Pull, "A"), pick(Push, "A")]);
        assert_eq!(s.day_type, FullBody);
        assert_eq!(s.pull_variant, "A");
    }

    #[test]
    fn unknown_variant_falls_back_to_a() {
        assert_eq!(suggest_day(&[pick(Push, "")]).push_variant, "A");
        assert_eq!(suggest_day(&[pick(Push, "C")]).push_variant, "A");
    }
}
