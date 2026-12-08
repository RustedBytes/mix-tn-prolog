// 1. With the `swi` feature, link libswipl (SWIPL_LIB_DIR, or what
//    `swipl --dump-runtime-variables` reports).
// 2. Write $OUT_DIR/files.rs: every Prolog source and lexicon of the program
//    (mixtn.pl, mix_lang.pl, langs/*), embedded for the SWI backend.
use std::path::{Path, PathBuf};

fn main() {
    let root = PathBuf::from(std::env::var("CARGO_MANIFEST_DIR").unwrap()).join("..");
    let mut files = Vec::new();
    for f in ["mixtn.pl", "mix_lang.pl"] {
        files.push(root.join(f));
    }
    collect(&root.join("langs"), &mut files);
    files.sort();
    let mut out = String::from("/// Every file of the program: (path relative to the program root, text).\npub const FILES: &[(&str, &str)] = &[\n");
    for f in &files {
        let rel = f.strip_prefix(&root).unwrap().to_string_lossy().replace('\\', "/");
        let abs = f.canonicalize().unwrap();
        out.push_str(&format!("    ({:?}, include_str!({:?})),\n", rel, abs.to_string_lossy()));
        println!("cargo:rerun-if-changed={}", abs.display());
    }
    out.push_str("];\n");
    let dest = PathBuf::from(std::env::var("OUT_DIR").unwrap()).join("files.rs");
    std::fs::write(dest, out).unwrap();

    println!("cargo:rerun-if-env-changed=SWIPL_LIB_DIR");
    if std::env::var_os("CARGO_FEATURE_SWI").is_none() {
        return;
    }
    if let Some(dir) = std::env::var_os("SWIPL_LIB_DIR") {
        println!("cargo:rustc-link-search=native={}", dir.to_string_lossy());
        return;
    }
    if let Ok(out) = std::process::Command::new("swipl").arg("--dump-runtime-variables").output() {
        let text = String::from_utf8_lossy(&out.stdout);
        for line in text.lines() {
            if let Some(v) = line.strip_prefix("PLLIBSWIPL=\"") {
                if let Some(dir) = Path::new(v.trim_end_matches("\";")).parent() {
                    println!("cargo:rustc-link-search=native={}", dir.display());
                }
            }
        }
    }
}

/// .pl files and lexicons (data/*.tsv) of the languages, not their tests or crates.
fn collect(dir: &Path, out: &mut Vec<PathBuf>) {
    for e in std::fs::read_dir(dir).unwrap() {
        let p = e.unwrap().path();
        let name = p.file_name().unwrap().to_string_lossy().to_string();
        if p.is_dir() {
            if name != "tests" && name != "rust" && name != "target" {
                collect(&p, out);
            }
        } else if name.ends_with(".pl") || (name.ends_with(".tsv") && dir.ends_with("data")) {
            out.push(p);
        }
    }
}
