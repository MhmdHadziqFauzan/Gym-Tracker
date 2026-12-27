//! Backup file validation and migration (spec section 5.4). Pure: takes and
//! returns JSON text, never touches files.
//!
//! Format (schema version 1):
//!
//! ```json
//! {
//!   "format": "gym-tracker-backup",
//!   "schemaVersion": 1,
//!   "exportedAt": "2026-12-21T10:00:00Z",
//!   "settings": {},
//!   "programDays": [{ "dayId": "mon", ... }],
//!   "sessions":    [{ "id": "...", "date": "YYYY-MM-DD", ... }],
//!   "sets":        [{ "id": "...", "sessionId": "...", "date": "YYYY-MM-DD",
//!                     "exerciseCode": "022", "setNumber": 1,
//!                     "weightKg": 40 | null, "reps": 12 | null, ... }],
//!   "cardio":      [{ "id": "...", "date": "YYYY-MM-DD", "exerciseCode": "061",
//!                     "minutes": 30, ... }],
//!   "bodyWeight":  [{ "date": "YYYY-MM-DD", "weightKg": 70.5 }]
//! }
//! ```
//!
//! Unknown extra fields are kept, so newer optional fields survive a round trip.

use serde_json::{Map, Value};

use crate::api::model::{BackupError, BackupSummary};
use crate::date;

pub const FORMAT: &str = "gym-tracker-backup";
pub const CURRENT_SCHEMA_VERSION: u32 = 1;
/// The oldest schema version that [`migrate`] can upgrade.
pub const OLDEST_SCHEMA_VERSION: u32 = 1;

/// Checks a backup in the current schema version.
pub fn validate(json: &str) -> Result<BackupSummary, BackupError> {
    let root = parse_root(json)?;
    let version = schema_version(&root)?;
    if version != CURRENT_SCHEMA_VERSION {
        return Err(BackupError::UnsupportedVersion { version });
    }
    check_current(&root)
}

/// Upgrades a backup from any supported older version to the current one and
/// validates the result. Returns the upgraded JSON text.
pub fn migrate(json: &str) -> Result<String, BackupError> {
    let mut root = parse_root(json)?;
    let version = schema_version(&root)?;
    if !(OLDEST_SCHEMA_VERSION..=CURRENT_SCHEMA_VERSION).contains(&version) {
        return Err(BackupError::UnsupportedVersion { version });
    }
    // One step per schema change: `MIGRATIONS[i]` upgrades version
    // `OLDEST_SCHEMA_VERSION + i` to the next one. Empty while only version 1
    // exists.
    const MIGRATIONS: &[fn(&mut Map<String, Value>)] = &[];
    for step in &MIGRATIONS[(version - OLDEST_SCHEMA_VERSION) as usize..] {
        step(&mut root);
    }
    root.insert("schemaVersion".into(), CURRENT_SCHEMA_VERSION.into());
    check_current(&root)?;
    serde_json::to_string(&Value::Object(root)).map_err(|e| BackupError::InvalidJson {
        message: e.to_string(),
    })
}

fn parse_root(json: &str) -> Result<Map<String, Value>, BackupError> {
    let value: Value = serde_json::from_str(json).map_err(|e| BackupError::InvalidJson {
        message: e.to_string(),
    })?;
    let Value::Object(root) = value else {
        return Err(BackupError::WrongFormat);
    };
    if root.get("format").and_then(Value::as_str) != Some(FORMAT) {
        return Err(BackupError::WrongFormat);
    }
    Ok(root)
}

fn schema_version(root: &Map<String, Value>) -> Result<u32, BackupError> {
    root.get("schemaVersion")
        .and_then(Value::as_u64)
        .and_then(|v| u32::try_from(v).ok())
        .ok_or_else(|| invalid("schemaVersion", "must be a positive integer"))
}

fn check_current(root: &Map<String, Value>) -> Result<BackupSummary, BackupError> {
    let exported_at = string(root, "exportedAt", "exportedAt")?.to_owned();
    if !root.get("settings").is_some_and(Value::is_object) {
        return Err(invalid("settings", "must be an object"));
    }

    let program_days = array(root, "programDays")?;
    for (i, day) in program_days.iter().enumerate() {
        let day = object(day, &format!("programDays[{i}]"))?;
        string(day, "dayId", &format!("programDays[{i}].dayId"))?;
    }

    let sessions = array(root, "sessions")?;
    let mut session_ids = std::collections::HashSet::new();
    for (i, s) in sessions.iter().enumerate() {
        let path = format!("sessions[{i}]");
        let s = object(s, &path)?;
        session_ids.insert(string(s, "id", &format!("{path}.id"))?);
        date_field(s, "date", &format!("{path}.date"))?;
    }

    let sets = array(root, "sets")?;
    for (i, s) in sets.iter().enumerate() {
        let path = format!("sets[{i}]");
        let s = object(s, &path)?;
        let session_id = string(s, "sessionId", &format!("{path}.sessionId"))?;
        if !session_ids.contains(session_id) {
            return Err(invalid(
                &format!("{path}.sessionId"),
                "session not in file",
            ));
        }
        date_field(s, "date", &format!("{path}.date"))?;
        exercise_code(s, &format!("{path}.exerciseCode"))?;
        let set_number = s.get("setNumber").and_then(Value::as_u64);
        if !set_number.is_some_and(|n| n >= 1) {
            return Err(invalid(&format!("{path}.setNumber"), "must be >= 1"));
        }
        optional_non_negative(s, "weightKg", &format!("{path}.weightKg"))?;
        if let Some(reps) = s.get("reps").filter(|v| !v.is_null()) {
            if reps.as_u64().is_none() {
                return Err(invalid(
                    &format!("{path}.reps"),
                    "must be an integer >= 0 or null",
                ));
            }
        }
    }

    let cardio = array(root, "cardio")?;
    for (i, c) in cardio.iter().enumerate() {
        let path = format!("cardio[{i}]");
        let c = object(c, &path)?;
        date_field(c, "date", &format!("{path}.date"))?;
        exercise_code(c, &format!("{path}.exerciseCode"))?;
        if c.get("minutes").and_then(Value::as_u64).is_none() {
            return Err(invalid(
                &format!("{path}.minutes"),
                "must be an integer >= 0",
            ));
        }
    }

    let body_weight = array(root, "bodyWeight")?;
    for (i, b) in body_weight.iter().enumerate() {
        let path = format!("bodyWeight[{i}]");
        let b = object(b, &path)?;
        date_field(b, "date", &format!("{path}.date"))?;
        if !b
            .get("weightKg")
            .and_then(Value::as_f64)
            .is_some_and(|w| w > 0.0)
        {
            return Err(invalid(&format!("{path}.weightKg"), "must be a number > 0"));
        }
    }

    let count = |v: &Vec<Value>| v.len() as u32;
    Ok(BackupSummary {
        schema_version: CURRENT_SCHEMA_VERSION,
        exported_at,
        program_day_count: count(program_days),
        session_count: count(sessions),
        set_count: count(sets),
        cardio_count: count(cardio),
        body_weight_count: count(body_weight),
    })
}

fn invalid(path: &str, message: &str) -> BackupError {
    BackupError::InvalidField {
        path: path.to_owned(),
        message: message.to_owned(),
    }
}

fn array<'a>(root: &'a Map<String, Value>, key: &str) -> Result<&'a Vec<Value>, BackupError> {
    root.get(key)
        .and_then(Value::as_array)
        .ok_or_else(|| invalid(key, "must be an array"))
}

fn object<'a>(value: &'a Value, path: &str) -> Result<&'a Map<String, Value>, BackupError> {
    value
        .as_object()
        .ok_or_else(|| invalid(path, "must be an object"))
}

fn string<'a>(obj: &'a Map<String, Value>, key: &str, path: &str) -> Result<&'a str, BackupError> {
    obj.get(key)
        .and_then(Value::as_str)
        .filter(|s| !s.is_empty())
        .ok_or_else(|| invalid(path, "must be non-empty text"))
}

fn date_field(obj: &Map<String, Value>, key: &str, path: &str) -> Result<(), BackupError> {
    let text = string(obj, key, path)?;
    date::parse(text)
        .map(|_| ())
        .map_err(|_| invalid(path, "must be a YYYY-MM-DD date"))
}

fn exercise_code(obj: &Map<String, Value>, path: &str) -> Result<(), BackupError> {
    let code = obj
        .get("exerciseCode")
        .and_then(Value::as_str)
        .unwrap_or_default();
    if code.len() == 3 && code.bytes().all(|b| b.is_ascii_digit()) {
        Ok(())
    } else {
        Err(invalid(path, "must be a 3-digit code"))
    }
}

fn optional_non_negative(
    obj: &Map<String, Value>,
    key: &str,
    path: &str,
) -> Result<(), BackupError> {
    match obj.get(key) {
        None | Some(Value::Null) => Ok(()),
        Some(v) if v.as_f64().is_some_and(|n| n >= 0.0) => Ok(()),
        Some(_) => Err(invalid(path, "must be a number >= 0 or null")),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn valid_backup() -> Value {
        json!({
            "format": "gym-tracker-backup",
            "schemaVersion": 1,
            "exportedAt": "2026-12-23T10:00:00Z",
            "settings": { "plateSizesKg": [2.5, 5, 10] },
            "programDays": [{ "dayId": "mon", "title": "Full Body", "exercises": [] }],
            "sessions": [{ "id": "s1", "date": "2026-12-23", "dayId": "wed" }],
            "sets": [
                { "id": "a", "sessionId": "s1", "date": "2026-12-23", "exerciseCode": "031",
                  "setNumber": 1, "weightKg": 40, "reps": 12, "rir": null },
                { "id": "b", "sessionId": "s1", "date": "2026-12-23", "exerciseCode": "031",
                  "setNumber": 2, "weightKg": null, "reps": null }
            ],
            "cardio": [{ "id": "c", "date": "2026-12-23", "exerciseCode": "061", "minutes": 30 }],
            "bodyWeight": [{ "date": "2026-12-23", "weightKg": 70.5 }],
            "extraFieldFromNewerApp": true
        })
    }

    fn with(mut v: Value, pointer: &str, new: Value) -> String {
        *v.pointer_mut(pointer).unwrap() = new;
        v.to_string()
    }

    fn invalid_path(result: Result<BackupSummary, BackupError>) -> String {
        match result {
            Err(BackupError::InvalidField { path, .. }) => path,
            other => panic!("expected InvalidField, got {other:?}"),
        }
    }

    #[test]
    fn valid_backup_summary() {
        let summary = validate(&valid_backup().to_string()).unwrap();
        assert_eq!(
            summary,
            BackupSummary {
                schema_version: 1,
                exported_at: "2026-12-23T10:00:00Z".into(),
                program_day_count: 1,
                session_count: 1,
                set_count: 2,
                cardio_count: 1,
                body_weight_count: 1,
            }
        );
    }

    #[test]
    fn broken_json_and_wrong_format() {
        assert!(matches!(
            validate("{ not json"),
            Err(BackupError::InvalidJson { .. })
        ));
        assert!(matches!(validate("[]"), Err(BackupError::WrongFormat)));
        assert!(matches!(
            validate(r#"{"format":"something-else"}"#),
            Err(BackupError::WrongFormat)
        ));
    }

    #[test]
    fn versions_newer_or_older_than_supported_are_rejected() {
        let newer = with(valid_backup(), "/schemaVersion", json!(2));
        assert_eq!(
            validate(&newer),
            Err(BackupError::UnsupportedVersion { version: 2 })
        );
        assert_eq!(
            migrate(&newer),
            Err(BackupError::UnsupportedVersion { version: 2 })
        );
        let older = with(valid_backup(), "/schemaVersion", json!(0));
        assert_eq!(
            migrate(&older),
            Err(BackupError::UnsupportedVersion { version: 0 })
        );
        let missing = with(valid_backup(), "/schemaVersion", Value::Null);
        assert_eq!(invalid_path(validate(&missing)), "schemaVersion");
    }

    #[test]
    fn broken_records_point_to_the_bad_field() {
        let cases = [
            ("/sets/0/reps", json!(-1), "sets[0].reps"),
            ("/sets/0/weightKg", json!(-5), "sets[0].weightKg"),
            ("/sets/0/weightKg", json!("berat"), "sets[0].weightKg"),
            ("/sets/1/setNumber", json!(0), "sets[1].setNumber"),
            ("/sets/0/exerciseCode", json!("31"), "sets[0].exerciseCode"),
            ("/sets/0/sessionId", json!("ghost"), "sets[0].sessionId"),
            ("/sets/0/date", json!("2026-02-30"), "sets[0].date"),
            ("/sessions/0/date", json!("kemarin"), "sessions[0].date"),
            ("/bodyWeight/0/weightKg", json!(0), "bodyWeight[0].weightKg"),
            ("/cardio/0/minutes", json!(null), "cardio[0].minutes"),
            ("/programDays/0/dayId", json!(""), "programDays[0].dayId"),
            ("/sets", json!({}), "sets"),
            ("/settings", json!([]), "settings"),
            ("/exportedAt", json!(5), "exportedAt"),
        ];
        for (pointer, value, expected) in cases {
            let json = with(valid_backup(), pointer, value);
            assert_eq!(invalid_path(validate(&json)), expected, "{pointer}");
        }
    }

    #[test]
    fn migrate_current_version_round_trips_and_keeps_unknown_fields() {
        let out = migrate(&valid_backup().to_string()).unwrap();
        let back: Value = serde_json::from_str(&out).unwrap();
        assert_eq!(back, valid_backup());
        assert!(validate(&out).is_ok());
    }

    #[test]
    fn migrate_rejects_broken_files_too() {
        let broken = with(valid_backup(), "/sets/0/reps", json!("dua belas"));
        assert!(matches!(
            migrate(&broken),
            Err(BackupError::InvalidField { .. })
        ));
    }
}
