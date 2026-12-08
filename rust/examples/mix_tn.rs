//! Reads lines from stdin and prints one result per line.
//!   cargo run --release --example mix_tn -- tn|itn|asr|asr_drop|asr_punct|flag|segments|tokens|sentences [languages=ru,en] [default_language=ru] [foreign_words=host]
//! Engine switch: MIX_TN_ENGINE=swi (with --features swi).
use mix_tn_prolog::{Backend, ItnOptions, Lang, MixOptions, Piece, Tn};
use std::io::{BufRead, Write};

fn run<B: Backend>(mode: &str, o: &MixOptions) {
    let mut tn = Tn::<B>::new();
    let stdin = std::io::stdin();
    let mut out = std::io::stdout().lock();
    for line in stdin.lock().lines() {
        let line = line.unwrap();
        let r = match mode {
            "tn" => tn.normalize_with(&line, o),
            "itn" => tn.denormalize_with(&line, o),
            "asr" => tn.denormalize_asr_with(&line, o, &ItnOptions::default()),
            "asr_drop" => tn.denormalize_asr_with(&line, o, &ItnOptions { drop_fillers: true, ..Default::default() }),
            "asr_punct" => tn.denormalize_asr_with(&line, o, &ItnOptions { drop_fillers: true, punctuate: true, ..Default::default() }),
            "flag" => tn.flag_uncertain_with(&line, o).into_iter().map(|s| format!("{}:{}:{}", s.start, s.stop, s.category)).collect::<Vec<_>>().join("|"),
            "segments" => tn
                .pieces(&line, o)
                .into_iter()
                .filter_map(|p| match p {
                    Piece::Segment(s) => Some(format!("{}{}:{}", s.language.code(), if s.evidence { "" } else { "?" }, s.text)),
                    Piece::Gap { .. } => None,
                })
                .collect::<Vec<_>>()
                .join(" | "),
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
    let mut o = MixOptions::default();
    for a in &args[1.min(args.len())..] {
        let (k, v) = a.split_once('=').expect("key=value");
        match k {
            "languages" => o.languages = v.split(',').map(|l| Lang::from_code(l).expect("language")).collect(),
            "default_language" => o.default_language = Lang::from_code(v),
            "foreign_words" => o.foreign_words = Some(v.into()),
            _ => panic!("unknown option {k}"),
        }
    }
    match std::env::var("MIX_TN_ENGINE").as_deref() {
        #[cfg(feature = "swi")]
        Ok("swi") => run::<mix_tn_prolog::SwiBackend>(mode, &o),
        _ => run::<mix_tn_prolog::ScryerBackend>(mode, &o),
    }
}
