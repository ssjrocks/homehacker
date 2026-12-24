// Compiles simavr (fetched by tools/fetch_deps.sh) and our small C wrapper into the crate.
use std::path::PathBuf;

fn main() {
    let root = PathBuf::from(std::env::var("CARGO_MANIFEST_DIR").unwrap()).join("../..");
    let sim = root.join("vendor/simavr/simavr/sim");
    assert!(sim.exists(), "simavr is missing: run tools/fetch_deps.sh first");
    // The ELF, DWARF and command-line parts need libraries we don't use.
    let skip = ["sim_elf.c", "sim_dwarf.c", "run_avr.c"];
    let mut b = cc::Build::new();
    b.include("csrc/config")
        .include(&sim)
        .include(sim.join(".."))
        .include(root.join("third_party/avr-libc"))
        .opt_level(3)
        .warnings(false);
    for e in std::fs::read_dir(&sim).unwrap() {
        let p = e.unwrap().path();
        let name = p.file_name().unwrap().to_string_lossy().into_owned();
        if name.ends_with(".c") && !skip.contains(&name.as_str()) {
            b.file(p);
        }
    }
    b.file(sim.join("../cores/sim_mega328.c"));
    b.file(sim.join("../cores/sim_megax8.c"));
    b.file("csrc/avr_shim.c");
    b.compile("hh_simavr");
    println!("cargo:rerun-if-changed=csrc");
    println!("cargo:rerun-if-changed=build.rs");
}
