//! Small app updates (lib/data/app_updates.dart).

use std::path::Path;

/// Builds the new APK from the installed one and a patch.
pub fn apply_patch(old: String, patch: String, target: String, size: u64) -> Result<(), String> {
    crate::patch::apply(Path::new(&old), Path::new(&patch), Path::new(&target), size)
        .map_err(|e| e.to_string())
}
