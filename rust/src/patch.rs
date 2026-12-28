//! Small app updates: the installed APK plus a patch (bsdiff format) gives the
//! new APK. The caller checks size and SHA-256 of the result.

use std::fs::{self, File};
use std::io::{self, BufWriter, Write};
use std::path::Path;

use qbsdiff::Bspatch;

/// Writes the new file to `target`. Refuses a patch that announces another
/// size than `size`, before writing anything.
pub fn apply(old: &Path, patch: &Path, target: &Path, size: u64) -> io::Result<()> {
    let patch = fs::read(patch)?;
    let patch = Bspatch::new(&patch)?;
    if patch.hint_target_size() != size {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "the patch makes a file of another size",
        ));
    }
    let old = fs::read(old)?;
    let mut out = BufWriter::new(File::create(target)?);
    patch.apply(&old, &mut out)?;
    out.flush()
}

#[cfg(test)]
mod tests {
    use super::*;
    use qbsdiff::Bsdiff;

    #[test]
    fn rebuilds_the_new_file_and_refuses_a_wrong_patch() {
        let dir = std::env::temp_dir().join(format!("gym_core_patch_{}", std::process::id()));
        fs::create_dir_all(&dir).unwrap();
        let path = |name: &str| dir.join(name);
        let old: Vec<u8> = (0..200_000u64).map(|i| (i * i % 251) as u8).collect();
        let mut new = old.clone();
        new.splice(1000..1010, *b"a longer piece");
        new[150_000] ^= 1;
        let mut patch = Vec::new();
        Bsdiff::new(&old, &new)
            .compare(io::Cursor::new(&mut patch))
            .unwrap();
        assert!(patch.len() < 2000);
        fs::write(path("old"), &old).unwrap();
        fs::write(path("patch"), &patch).unwrap();

        let size = new.len() as u64;
        apply(&path("old"), &path("patch"), &path("new"), size).unwrap();
        assert_eq!(fs::read(path("new")).unwrap(), new);

        assert!(apply(&path("old"), &path("patch"), &path("no"), size + 1).is_err());
        assert!(!path("no").exists());
        fs::write(path("patch"), b"not a patch").unwrap();
        assert!(apply(&path("old"), &path("patch"), &path("no"), size).is_err());
        fs::remove_dir_all(&dir).unwrap();
    }
}
