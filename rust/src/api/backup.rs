//! Backup file API (spec sections 5.4 and 6).

use super::model::{BackupError, BackupSummary};

/// Checks a backup file in the current schema version.
pub fn validate_backup(json: String) -> Result<BackupSummary, BackupError> {
    crate::backup::validate(&json)
}

/// Upgrades a backup file to the current schema version.
pub fn migrate_backup(json: String) -> Result<String, BackupError> {
    crate::backup::migrate(&json)
}
