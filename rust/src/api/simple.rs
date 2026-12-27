/// Smoke-test function for the Dart <-> Rust bridge (milestone M0).
///
/// Pure: no I/O, no clock, no network. The text is shown as-is in the UI,
/// so it is written in English.
#[flutter_rust_bridge::frb(sync)]
pub fn hello() -> String {
    format!("Hello from Rust (gym_core {})", env!("CARGO_PKG_VERSION"))
}

#[flutter_rust_bridge::frb(init)]
pub fn init_app() {
    flutter_rust_bridge::setup_default_user_utils();
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn hello_mentions_crate_and_version() {
        let text = hello();
        assert!(text.starts_with("Hello from Rust"));
        assert!(text.contains(env!("CARGO_PKG_VERSION")));
    }
}
