//! Data types shared with Dart (spec section 6). Plain data, no behaviour.

/// How the weight of an exercise is loaded; decides the next weight step.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LoadType {
    Selectorized,
    PlateLoaded,
    Dumbbell,
    Cardio,
}

/// Exercise type, used for the default rest time.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ExerciseKind {
    Compound,
    Isolation,
    Core,
    Cardio,
}

/// Weight steps available for one exercise.
#[derive(Debug, Clone, PartialEq)]
pub struct LoadConfig {
    pub load_type: LoadType,
    /// Step for selectorized and plate-loaded machines (total, both sides).
    pub increment_kg: f64,
    /// Dumbbells on the rack, in any order.
    pub dumbbell_weights_kg: Vec<f64>,
}

/// One logged set of the previous session.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct SetResult {
    pub weight_kg: Option<f64>,
    pub reps: Option<u32>,
    /// Reps in reserve (0-4), optional.
    pub rir: Option<u8>,
}

/// Planned sets x reps of an exercise.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Target {
    pub sets: u32,
    pub reps_min: u32,
    pub reps_max: u32,
}

/// What to do in the next session. `reason` is English UI text.
#[derive(Debug, Clone, PartialEq)]
pub enum Suggestion {
    /// The exercise has never been logged.
    NoData,
    /// Keep the weight and chase reps.
    Hold { weight_kg: f64, reason: String },
    /// Add weight.
    Increase {
        from_kg: f64,
        to_kg: f64,
        reason: String,
    },
    /// Deload week: lighter and one set fewer.
    Deload {
        to_kg: f64,
        sets: u32,
        reason: String,
    },
}

/// A logged set (Firestore `sets`, spec 5.2).
#[derive(Debug, Clone, PartialEq)]
pub struct SetRecord {
    pub session_id: String,
    /// `YYYY-MM-DD`.
    pub date: String,
    pub exercise_code: String,
    pub set_number: u32,
    pub weight_kg: Option<f64>,
    pub reps: Option<u32>,
}

/// A training session (Firestore `sessions`, spec 5.2).
#[derive(Debug, Clone, PartialEq)]
pub struct SessionRecord {
    pub id: String,
    /// `YYYY-MM-DD`.
    pub date: String,
}

/// Best values of one exercise on one date.
#[derive(Debug, Clone, PartialEq)]
pub struct StatPoint {
    pub date: String,
    pub max_weight_kg: f64,
    /// Best estimated one-rep max of the day (Epley).
    pub best_e1rm_kg: f64,
}

/// Progress chart data of one exercise.
#[derive(Debug, Clone, PartialEq)]
pub struct ExerciseStats {
    /// One point per date, oldest first.
    pub points: Vec<StatPoint>,
    pub best_weight_kg: Option<f64>,
    pub best_e1rm_kg: Option<f64>,
}

/// Sessions and volume of one week (Monday to Sunday).
#[derive(Debug, Clone, PartialEq)]
pub struct WeekSummary {
    /// Monday of the week, `YYYY-MM-DD`.
    pub week_start: String,
    pub session_count: u32,
    /// Sum of weight x reps of all sets in the week.
    pub volume_kg: f64,
}

/// What a backup file contains (shown before importing).
#[derive(Debug, Clone, PartialEq)]
pub struct BackupSummary {
    pub schema_version: u32,
    pub exported_at: String,
    pub program_day_count: u32,
    pub session_count: u32,
    pub set_count: u32,
    pub cardio_count: u32,
    pub body_weight_count: u32,
}

/// Why a backup file was rejected.
#[derive(Debug, Clone, PartialEq)]
pub enum BackupError {
    /// Not valid JSON at all.
    InvalidJson { message: String },
    /// Valid JSON, but not a Gym Tracker backup.
    WrongFormat,
    /// Made by a newer app version, or a version this app cannot read.
    UnsupportedVersion { version: u32 },
    /// A required field is missing or has the wrong type. `path` is like
    /// `sets[3].reps`.
    InvalidField { path: String, message: String },
}

/// A date string was not `YYYY-MM-DD` or not a real calendar date.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DateError {
    pub input: String,
}

/// One exercise of today's program, in program order (session picker).
#[derive(Debug, Clone, PartialEq)]
pub struct PlanItem {
    pub exercise_code: String,
    pub equipment_id: String,
    pub kind: ExerciseKind,
}

/// State of an equipment or exercise in the session picker.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ChoiceStatus {
    /// The best next pick (exactly one equipment and one exercise).
    Recommended,
    /// Allowed now.
    Available,
    /// Already logged in this session.
    Done,
    /// Skipped in this session (machine taken, short on time, or jumped
    /// straight to the treadmill). Counts as finished for the picker.
    Skipped,
}

/// An exercise of today's program on one equipment.
#[derive(Debug, Clone, PartialEq)]
pub struct ExerciseChoice {
    pub exercise_code: String,
    pub status: ChoiceStatus,
}

/// An equipment used today, with its exercises in program order.
#[derive(Debug, Clone, PartialEq)]
pub struct EquipmentChoice {
    pub equipment_id: String,
    pub status: ChoiceStatus,
    pub exercises: Vec<ExerciseChoice>,
}

/// What the user may pick next in a session. `hint` is English UI text.
#[derive(Debug, Clone, PartialEq)]
pub struct SessionChoices {
    /// In order of first use in the program.
    pub equipment: Vec<EquipmentChoice>,
    /// Compound exercises still recommended before anything else.
    pub opening_left: u32,
    pub hint: String,
    /// Equipment IDs for the start slider, at most 3: the recommended one,
    /// then equipment with a compound, then the rest.
    pub start_equipment: Vec<String>,
}

/// Training day type, chosen by the user each session (2026-12-24; Leg
/// added the same day at the owner's review).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum DayType {
    FullBody,
    Push,
    Pull,
    Leg,
}

/// The day type and variant ("A"/"B", empty for full body) of a past
/// session.
#[derive(Debug, Clone, PartialEq)]
pub struct DayPick {
    pub day_type: DayType,
    pub variant: String,
}

/// Which day type to train next. `reason` is English UI text.
#[derive(Debug, Clone, PartialEq)]
pub struct DaySuggestion {
    pub day_type: DayType,
    /// Variant of the recommended type (empty for leg and full body).
    pub variant: String,
    /// Next variant if the user picks Push or Pull instead.
    pub push_variant: String,
    pub pull_variant: String,
    pub reason: String,
}

/// One body-weight entry (spec 5.2 `body_weight/{date}`).
#[derive(Debug, Clone, PartialEq)]
pub struct WeightEntry {
    /// `YYYY-MM-DD`.
    pub date: String,
    pub weight_kg: f64,
}

/// One day of the body-weight chart.
#[derive(Debug, Clone, PartialEq)]
pub struct WeightPoint {
    pub date: String,
    pub weight_kg: f64,
    /// Mean of the entries in the 7 days ending on this date.
    pub average_kg: f64,
}

/// Body-weight summary for the Berat Badan screen and its chart (M4).
#[derive(Debug, Clone, PartialEq)]
pub struct WeightTrend {
    /// Oldest first, one per date (a later entry for the same date wins).
    pub points: Vec<WeightPoint>,
    pub latest: Option<WeightEntry>,
    /// Latest minus the entry before it.
    pub change_from_previous_kg: Option<f64>,
    /// Latest minus the last entry at least 7 days older.
    pub change_7d_kg: Option<f64>,
    /// Latest minus the first entry.
    pub change_total_kg: Option<f64>,
    /// Mean of the entries in the 7 days ending on the latest date.
    pub average_7d_kg: Option<f64>,
    pub min_kg: Option<f64>,
    pub max_kg: Option<f64>,
}

/// Muscle groups of the body map (spec 4.3).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, PartialOrd, Ord)]
pub enum Muscle {
    Chest,
    Shoulders,
    RearDelts,
    Biceps,
    Triceps,
    Forearms,
    Lats,
    UpperBack,
    Traps,
    LowerBack,
    Abs,
    Glutes,
    Quads,
    Hamstrings,
    Calves,
}

/// Muscles trained by one exercise: a set counts fully for the primary ones
/// and half for the secondary ones.
#[derive(Debug, Clone, PartialEq)]
pub struct ExerciseMuscles {
    pub exercise_code: String,
    pub primary: Vec<Muscle>,
    pub secondary: Vec<Muscle>,
}

/// How rested a muscle is.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum MuscleState {
    Fresh,
    Recovering,
    Tired,
}

/// Recent work of one muscle.
#[derive(Debug, Clone, PartialEq)]
pub struct MuscleLoad {
    pub muscle: Muscle,
    /// Effective sets in the 7 days ending today.
    pub sets_7d: f64,
    /// 0 (just trained hard) to 1 (fully rested). An estimate from the
    /// logged sets, nothing measured.
    pub recovery: f64,
    pub state: MuscleState,
    /// Days since the last set, `None` when not trained in the given sets.
    pub days_since: Option<u32>,
}

/// What makes a set a personal record.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RecordKind {
    /// Heaviest weight so far.
    Weight,
    /// Best estimated one-rep max so far (more reps with a known weight).
    OneRepMax,
}

/// A personal record of one exercise on one date.
#[derive(Debug, Clone, PartialEq)]
pub struct PersonalRecord {
    pub exercise_code: String,
    /// `YYYY-MM-DD`.
    pub date: String,
    pub kind: RecordKind,
    /// The set that made the record.
    pub weight_kg: f64,
    pub reps: u32,
    /// New and old best: weight or e1RM, depending on `kind`.
    pub value_kg: f64,
    pub previous_kg: f64,
}

/// Weeks in a row with enough workouts. `message` is English UI text.
#[derive(Debug, Clone, PartialEq)]
pub struct Consistency {
    pub streak_weeks: u32,
    pub best_streak_weeks: u32,
    pub this_week: u32,
    pub weekly_goal: u32,
    pub message: String,
    /// The next streak goal in weeks: 5, 10, 20, 30, then years.
    pub milestone_weeks: u32,
    /// The same goal in words, e.g. "1 year 6 months".
    pub milestone_label: String,
}

/// Progressive overload of one exercise: the last set of a session heavier
/// than its first.
#[derive(Debug, Clone, PartialEq)]
pub struct OverloadEntry {
    pub exercise_code: String,
    /// The latest session with this exercise, `YYYY-MM-DD`.
    pub date: String,
    /// First and last set of that session.
    pub first_kg: f64,
    pub last_kg: f64,
    /// Heaviest set of all given sessions.
    pub best_kg: f64,
    /// Whether the latest session was an overload.
    pub overloaded: bool,
    /// Sessions with an overload so far.
    pub overload_count: u32,
}

/// A milestone with its progress. Texts are English UI text.
#[derive(Debug, Clone, PartialEq)]
pub struct Badge {
    /// Stable ID such as `sessions_10`.
    pub id: String,
    /// Icon family: `sessions`, `volume`, `records`, `streak`, `variety`.
    pub family: String,
    pub title: String,
    pub description: String,
    pub progress: f64,
    pub target: f64,
    /// `YYYY-MM-DD` when the target was reached.
    pub unlocked_on: Option<String>,
}

/// This session against the previous one of the same day type. `message` is
/// English UI text.
#[derive(Debug, Clone, PartialEq)]
pub struct SessionComparison {
    pub volume_kg: f64,
    pub previous_volume_kg: Option<f64>,
    /// Volume change in percent, `None` without a previous session.
    pub change_percent: Option<f64>,
    /// Exercises with a heavier best set than last time.
    pub heavier_codes: Vec<String>,
    pub message: String,
}

/// Plates to put on each side of a plate-loaded machine.
#[derive(Debug, Clone, PartialEq)]
pub struct PlateLoad {
    /// Heaviest first.
    pub per_side_kg: Vec<f64>,
    /// Total weight that cannot be made with the plates (both sides).
    pub missing_kg: f64,
}

/// One lighter set before the working sets.
#[derive(Debug, Clone, PartialEq)]
pub struct WarmupSet {
    pub weight_kg: f64,
    pub reps: u32,
}
