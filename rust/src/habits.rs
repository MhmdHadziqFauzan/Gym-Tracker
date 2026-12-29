//! Weekly streak and milestones (spec 6). Pure.

use std::collections::{BTreeMap, BTreeSet, HashSet};

use crate::api::model::{Badge, Consistency, DateError, SessionRecord, SetRecord};
use crate::date;
use crate::records::personal_records;

/// Weeks in a row in which `weekly_goal` workouts were done.
///
/// Forgiving on purpose: a week with fewer workouts than the goal (but at
/// least one) pauses the streak instead of breaking it, and the running week
/// never breaks it. Only a finished week without any workout starts over.
pub fn consistency(
    dates: &[String],
    weekly_goal: u32,
    today: &str,
) -> Result<Consistency, DateError> {
    let goal = weekly_goal.max(1);
    let this_monday = date::monday_of(date::parse(today)?);
    let weeks = workouts_per_week(dates, this_monday + 6)?;
    let this_week = weeks.get(&this_monday).map_or(0, |d| d.len() as u32);
    let (mut streak, mut best) = (0, 0);
    if let Some(&first) = weeks.keys().next() {
        for monday in (first..=this_monday).step_by(7) {
            let count = weeks.get(&monday).map_or(0, |d| d.len() as u32);
            if count >= goal {
                streak += 1;
            } else if count == 0 && monday != this_monday {
                streak = 0;
            }
            best = best.max(streak);
        }
    }
    let left = goal.saturating_sub(this_week);
    let message = match (left, streak) {
        (0, 0 | 1) => "Weekly goal reached. Nice start!".to_owned(),
        (0, n) => format!("Weekly goal reached, {n} weeks in a row."),
        (1, _) => "One more workout to reach your weekly goal.".to_owned(),
        (n, 0) => format!("{n} workouts to go this week."),
        (n, _) => format!("{n} workouts to go to grow your streak."),
    };
    let milestone_weeks = next_milestone(streak);
    Ok(Consistency {
        streak_weeks: streak,
        best_streak_weeks: best,
        this_week,
        weekly_goal: goal,
        message,
        milestone_weeks,
        milestone_label: weeks_label(milestone_weeks),
    })
}

/// Weeks in a year, for streak goals.
const YEAR: u32 = 52;

/// The streak goal after `streak` weeks (owner, 2026-12-29): 5, 10, 20, 30,
/// 1 year, 1.5 years, 2 years, then every year.
fn next_milestone(streak: u32) -> u32 {
    [5, 10, 20, 30, YEAR, YEAR * 3 / 2]
        .into_iter()
        .find(|goal| *goal > streak)
        .unwrap_or_else(|| (streak / YEAR + 1).max(2) * YEAR)
}

fn weeks_label(weeks: u32) -> String {
    match (weeks / YEAR, weeks % YEAR) {
        (0, _) => format!("{weeks} weeks"),
        (1, 0) => "1 year".to_owned(),
        (1, _) => "1 year 6 months".to_owned(),
        (years, _) => format!("{years} years"),
    }
}

type Weeks = BTreeMap<date::DayNumber, BTreeSet<date::DayNumber>>;

fn workouts_per_week(dates: &[String], until: date::DayNumber) -> Result<Weeks, DateError> {
    let mut weeks: Weeks = BTreeMap::new();
    for d in dates {
        let day = date::parse(d)?;
        if day <= until {
            weeks.entry(date::monday_of(day)).or_default().insert(day);
        }
    }
    Ok(weeks)
}

/// (target, title) per family.
const SESSIONS: [(u32, &str); 6] = [
    (1, "First step"),
    (10, "Warmed up"),
    (25, "Regular"),
    (50, "Half century"),
    (100, "Triple digits"),
    (200, "Part of the furniture"),
];
const VOLUME_T: [(u32, &str); 5] = [
    (10, "Ten tonnes"),
    (50, "Heavy hauler"),
    (100, "Freight train"),
    (250, "Crane"),
    (500, "Mountain mover"),
];
const RECORDS: [(u32, &str); 4] = [
    (1, "New best"),
    (10, "Record collector"),
    (25, "Unstoppable"),
    (50, "Limit breaker"),
];
const STREAKS: [(u32, &str); 4] = [
    (2, "Back again"),
    (4, "One solid month"),
    (8, "Habit formed"),
    (16, "Iron routine"),
];
const VARIETY: [(u32, &str); 3] = [
    (10, "Explorer"),
    (25, "All-rounder"),
    (45, "Gym cartographer"),
];

/// All milestones with progress, grouped by family, in ascending order.
pub fn badges(
    sessions: &[SessionRecord],
    sets: &[SetRecord],
    weekly_goal: u32,
) -> Result<Vec<Badge>, DateError> {
    let mut session_days = BTreeSet::new();
    for s in sessions {
        session_days.insert(date::parse(&s.date)?);
    }
    let mut volume: BTreeMap<date::DayNumber, f64> = BTreeMap::new();
    let mut by_day: Vec<(date::DayNumber, &str)> = vec![];
    for s in sets {
        let day = date::parse(&s.date)?;
        if let (Some(w), Some(r)) = (s.weight_kg, s.reps) {
            *volume.entry(day).or_default() += w.max(0.0) * f64::from(r) / 1000.0;
        }
        by_day.push((day, &s.exercise_code));
    }
    by_day.sort_unstable();
    let mut seen = HashSet::new();
    let new_exercises: Vec<(date::DayNumber, f64)> = by_day
        .into_iter()
        .filter(|(_, code)| seen.insert(*code))
        .map(|(day, _)| (day, 1.0))
        .collect();
    let mut record_days: Vec<date::DayNumber> = vec![];
    for r in personal_records(sets)? {
        record_days.push(date::parse(&r.date)?);
    }
    record_days.sort_unstable();

    let one = |days: Vec<date::DayNumber>| days.into_iter().map(|d| (d, 1.0)).collect::<Vec<_>>();
    let mut out = vec![];
    let mut family = |name: &str,
                      steps: &[(u32, &str)],
                      events: &[(date::DayNumber, f64)],
                      text: &dyn Fn(u32) -> String| {
        for (target, title) in steps {
            let target_value = f64::from(*target);
            let (mut progress, mut unlocked_on) = (0.0, None);
            for (day, amount) in events {
                progress += amount;
                if progress >= target_value && unlocked_on.is_none() {
                    unlocked_on = Some(date::format(*day));
                }
            }
            out.push(Badge {
                id: format!("{name}_{target}"),
                family: name.to_owned(),
                title: (*title).to_owned(),
                description: text(*target),
                progress: progress.min(target_value),
                target: target_value,
                unlocked_on,
            });
        }
    };
    let volume_events: Vec<_> = volume.into_iter().collect();
    family(
        "sessions",
        &SESSIONS,
        &one(session_days.iter().copied().collect()),
        &|n| {
            if n == 1 {
                "Finish your first workout".to_owned()
            } else {
                format!("Finish {n} workouts")
            }
        },
    );
    family(
        "streak",
        &STREAKS,
        &streak_events(&session_days, weekly_goal.max(1)),
        &|n| format!("Reach your weekly goal {n} weeks in a row"),
    );
    family("records", &RECORDS, &one(record_days), &|n| {
        if n == 1 {
            "Beat a personal record".to_owned()
        } else {
            format!("Beat {n} personal records")
        }
    });
    family("volume", &VOLUME_T, &volume_events, &|n| {
        format!("Lift {n} tonnes in total")
    });
    family("variety", &VARIETY, &new_exercises, &|n| {
        format!("Try {n} different exercises")
    });
    Ok(out)
}

/// The day each week of the best streak so far was completed.
fn streak_events(days: &BTreeSet<date::DayNumber>, goal: u32) -> Vec<(date::DayNumber, f64)> {
    let mut weeks: BTreeMap<date::DayNumber, Vec<date::DayNumber>> = BTreeMap::new();
    for &d in days {
        weeks.entry(date::monday_of(d)).or_default().push(d);
    }
    let mut events = vec![];
    let (mut streak, mut previous) = (0usize, None);
    for (monday, done) in weeks {
        if previous.is_some_and(|p| monday - p > 7) {
            streak = 0;
        }
        previous = Some(monday);
        if let Some(day) = done.get(goal as usize - 1) {
            streak += 1;
            if streak > events.len() {
                events.push((*day, 1.0));
            }
        }
    }
    events
}

#[cfg(test)]
mod tests {
    use super::*;

    fn dates(list: &[&str]) -> Vec<String> {
        list.iter().map(|d| (*d).to_owned()).collect()
    }

    // Mondays: 2026-12-07, 14, 21, 28.
    #[test]
    fn counts_weeks_that_reach_the_goal() {
        let done = dates(&[
            "2026-12-07",
            "2026-12-09",
            "2026-12-14",
            "2026-12-16",
            "2026-12-21",
        ]);
        let c = consistency(&done, 2, "2026-12-22").unwrap();
        assert_eq!(
            (c.streak_weeks, c.best_streak_weeks, c.this_week),
            (2, 2, 1)
        );
        assert_eq!(c.message, "One more workout to reach your weekly goal.");
    }

    #[test]
    fn a_short_week_pauses_and_an_empty_week_resets() {
        let short = dates(&[
            "2026-12-07",
            "2026-12-08",
            "2026-12-14",
            "2026-12-21",
            "2026-12-22",
        ]);
        assert_eq!(
            consistency(&short, 2, "2026-12-27").unwrap().streak_weeks,
            2
        );
        let empty = dates(&["2026-12-07", "2026-12-08", "2026-12-21", "2026-12-22"]);
        let c = consistency(&empty, 2, "2026-12-27").unwrap();
        assert_eq!((c.streak_weeks, c.best_streak_weeks), (1, 1));
        assert_eq!(
            consistency(&empty, 2, "2027-01-08").unwrap().streak_weeks,
            0
        );
    }

    #[test]
    fn running_week_without_workouts_keeps_the_streak() {
        let done = dates(&["2026-12-14", "2026-12-15"]);
        let c = consistency(&done, 2, "2026-12-22").unwrap();
        assert_eq!((c.streak_weeks, c.this_week), (1, 0));
        assert_eq!(c.message, "2 workouts to go to grow your streak.");
    }

    #[test]
    fn streak_goals_grow() {
        let goals: Vec<u32> = [0, 4, 5, 10, 20, 30, 51, 52, 78, 104, 156, 500]
            .into_iter()
            .map(next_milestone)
            .collect();
        assert_eq!(
            goals,
            vec![5, 5, 10, 20, 30, 52, 52, 78, 104, 156, 208, 520]
        );
        assert_eq!(weeks_label(10), "10 weeks");
        assert_eq!(weeks_label(52), "1 year");
        assert_eq!(weeks_label(78), "1 year 6 months");
        assert_eq!(weeks_label(104), "2 years");
        let c = consistency(&dates(&["2026-12-21"]), 1, "2026-12-27").unwrap();
        assert_eq!((c.streak_weeks, c.milestone_weeks), (1, 5));
    }

    #[test]
    fn no_workouts_and_double_dates() {
        let c = consistency(&[], 3, "2026-12-27").unwrap();
        assert_eq!((c.streak_weeks, c.this_week, c.weekly_goal), (0, 0, 3));
        let c = consistency(&dates(&["2026-12-21", "2026-12-21"]), 0, "2026-12-27").unwrap();
        assert_eq!((c.this_week, c.weekly_goal, c.streak_weeks), (1, 1, 1));
        assert!(consistency(&dates(&["x"]), 3, "2026-12-27").is_err());
    }

    fn session(d: &str) -> SessionRecord {
        SessionRecord {
            id: d.to_owned(),
            date: d.to_owned(),
        }
    }

    fn set(d: &str, code: &str, weight: f64) -> SetRecord {
        SetRecord {
            session_id: d.to_owned(),
            date: d.to_owned(),
            exercise_code: code.to_owned(),
            set_number: 1,
            weight_kg: Some(weight),
            reps: Some(10),
        }
    }

    #[test]
    fn badges_unlock_on_the_day_the_target_is_reached() {
        let sessions = [
            session("2026-12-08"),
            session("2026-12-15"),
            session("2026-12-22"),
        ];
        let sets = [
            set("2026-12-08", "022", 100.0),
            set("2026-12-15", "022", 1000.0),
        ];
        let list = badges(&sessions, &sets, 1).unwrap();
        let of = |id: &str| list.iter().find(|b| b.id == id).unwrap();
        assert_eq!(of("sessions_1").unlocked_on.as_deref(), Some("2026-12-08"));
        assert_eq!(
            (
                of("sessions_10").progress,
                of("sessions_10").unlocked_on.clone()
            ),
            (3.0, None)
        );
        assert_eq!(of("records_1").unlocked_on.as_deref(), Some("2026-12-15"));
        assert_eq!(of("volume_10").unlocked_on.as_deref(), Some("2026-12-15"));
        assert_eq!(of("streak_2").unlocked_on.as_deref(), Some("2026-12-15"));
        assert_eq!(of("streak_4").progress, 3.0);
        assert_eq!(of("variety_10").progress, 1.0);
        let ids: HashSet<&str> = list.iter().map(|b| b.id.as_str()).collect();
        assert_eq!(ids.len(), list.len());
    }

    #[test]
    fn best_streak_is_not_counted_twice() {
        let days: BTreeSet<_> = [
            "2026-11-02",
            "2026-11-09",
            "2026-11-30",
            "2026-12-07",
            "2026-12-14",
        ]
        .iter()
        .map(|d| date::parse(d).unwrap())
        .collect();
        assert_eq!(streak_events(&days, 1).len(), 3);
    }
}
