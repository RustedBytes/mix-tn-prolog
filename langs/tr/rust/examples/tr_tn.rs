//! Reads lines from stdin and prints one result per line.
//!   cargo run --release --example tr_tn -- tn|itn|asr|asr_drop|flag|tokens|sentences [range_style=ile ...]
//! UK-style engine switch: TR_TN_ENGINE=swi (with --features swi).
use std::io::{BufRead, Write};
use tr_tn_prolog::{Engine, Options, Tn};

fn run<E: Engine>(mode: &str, opts: &Options) {
    let mut tn = Tn::<E>::new();
    let stdin = std::io::stdin();
    let mut out = std::io::stdout().lock();
    for line in stdin.lock().lines() {
        let line = line.unwrap();
        let r = match mode {
            "tn" => tn.normalize_with(&line, opts),
            "itn" => tn.denormalize(&line),
            "asr" => tn.denormalize_asr(&line),
            "asr_drop" => tn.denormalize_asr_with(&line, true),
            "flag" => tn.flag_uncertain(&line).into_iter().map(|s| format!("{}:{}:{}", s.start, s.stop, s.category)).collect::<Vec<_>>().join("|"),
            "tokens" => tn.tokenize(&line).into_iter().map(|s| format!("{}:{}:{}", s.start, s.stop, s.text)).collect::<Vec<_>>().join(" | "),
            "sentences" => tn.split_sentences(&line).into_iter().map(|s| s.text).collect::<Vec<_>>().join(" ⏎ "),
            _ => panic!("unknown mode {mode}"),
        };
        writeln!(out, "{r}").unwrap();
    }
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let mode = args.first().map(String::as_str).unwrap_or("tn");
    let mut o = Options::default();
    for a in &args[1.min(args.len())..] {
        let (k, v) = a.split_once('=').expect("key=value");
        match k {
            "range_style" => o.range_style = Some(v.into()),
            "letters" => o.letters = Some(v.into()),
            "currency_style" => o.currency_style = Some(v.into()),
            "spell_acronyms" => o.spell_acronyms = Some(v == "true"),
            "expand_abbreviations" => o.expand_abbreviations = Some(v == "true"),
            "foreign_words" => o.foreign_words = Some(v == "true"),
            _ => panic!("unknown option {k}"),
        }
    }
    match std::env::var("TR_TN_ENGINE").as_deref() {
        #[cfg(feature = "swi")]
        Ok("swi") => run::<tr_tn_prolog::SwiEngine>(mode, &o),
        _ => run::<tr_tn_prolog::ScryerEngine>(mode, &o),
    }
}
