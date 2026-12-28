//! Makes the small update file for a release (README, "Publishing an update"):
//! `cargo run --release --example make_patch -- old.apk new.apk update-from-X.Y.Z.patch`

use std::{env, fs, io::Cursor};

use qbsdiff::{Bsdiff, Bspatch};

fn main() {
    let args: Vec<String> = env::args().skip(1).collect();
    let [old, new, out] = args.as_slice() else {
        panic!("usage: make_patch old.apk new.apk update-from-X.Y.Z.patch");
    };
    let old = fs::read(old).expect("old APK");
    let new = fs::read(new).expect("new APK");
    let mut patch = Vec::new();
    Bsdiff::new(&old, &new)
        .compare(Cursor::new(&mut patch))
        .expect("diff");

    let mut again = Vec::with_capacity(new.len());
    Bspatch::new(&patch)
        .and_then(|p| p.apply(&old, &mut again))
        .expect("patch");
    assert!(again == new, "the patch does not give the new APK");
    fs::write(out, &patch).expect("write");
    println!("{out}: {} bytes instead of {}", patch.len(), new.len());
}
