fn main() {
    // Godot unloads the library before it ends. The network's threads may still be busy then, and
    // would run on in code that is gone. So it stays in memory.
    if std::env::var("CARGO_CFG_TARGET_OS").as_deref() == Ok("linux") {
        println!("cargo:rustc-cdylib-link-arg=-Wl,-z,nodelete");
    }
}
