//! English text normalization (TN), inverse normalization (ITN) including a
//! mode for speech recognizer output, a report of judgement calls,
//! tokenization and sentence splitting, written in Prolog and run on Scryer
//! Prolog (pure Rust, no C dependencies).
//!
//! The `.pl` sources are compiled into the binary with `include_str!`; the
//! same files run unchanged on SWI-Prolog (feature `swi`).
//!
//! ```no_run
//! use en_tn_prolog::Normalizer;
//! let mut tn = Normalizer::new();
//! assert_eq!(tn.normalize("I paid $1.50 in 1990."), "I paid one dollar and fifty cents in nineteen ninety.");
//! assert_eq!(tn.denormalize("on march fifteenth twenty twenty four"), "on March 15, 2024");
//! assert_eq!(tn.denormalize_asr("quarter to five"), "4:45");
//! ```

use scryer_prolog::{LeafAnswer, Machine, MachineBuilder, Term};

mod pool;
#[cfg(feature = "python")]
mod python;
pub use pool::{NormalizerPool, Pool};
pub use ScryerEngine as DefaultEngine;
#[cfg(feature = "swi")]
mod swi;
#[cfg(feature = "swi")]
pub use swi::{SwiEngine, SwiNormalizer, SwiPool};

/// Prolog sources, in load order. Each file's SWI-only header is dropped.
const SOURCES: &[(&str, &str)] = &[
    ("lib/en_chars.pl", include_str!("../../lib/en_chars.pl")),
    ("lib/en_numbers.pl", include_str!("../../lib/en_numbers.pl")),
    ("lib/en_lexicon.pl", include_str!("../../lib/en_lexicon.pl")),
    ("en_tokens.pl", include_str!("../../en_tokens.pl")),
    ("en_tn.pl", include_str!("../../en_tn.pl")),
    ("en_itn.pl", include_str!("../../en_itn.pl")),
    ("en_flag.pl", include_str!("../../en_flag.pl")),
];

/// Library imports and the few list predicates Scryer does not ship.
const SCRYER_PRELUDE: &str = r#"
:- use_module(library(dcgs)).
:- use_module(library(lists)).
:- use_module(library(between)).
:- use_module(library(iso_ext)).

last([X], X) :- !.
last([_|T], X) :- last(T, X).
"#;

/// Normalization options. `None` keeps the default.
#[derive(Clone, Debug, Default)]
pub struct Options {
    /// `us` ("one hundred five", default) | `uk` ("one hundred and five")
    pub and_style: Option<String>,
    /// `mdy` ("03/04/2024" = March fourth, default) | `dmy` (the third of April)
    pub date_order: Option<String>,
    /// Spell unknown all-caps words letter by letter (default true).
    pub spell_acronyms: Option<bool>,
    /// Expand abbreviations such as "Dr.", "etc." (default true).
    pub expand_abbreviations: Option<bool>,
    /// Your own readings, checked first: word (any case) -> spoken form.
    pub vocabulary: Vec<(String, String)>,
}

/// Inverse normalization options.
#[derive(Clone, Debug, Default)]
pub struct ItnOptions {
    /// Reserved (money is always written with symbols: "$100").
    pub currency_symbols: bool,
    /// ASR: remove hesitations ("uh", "um", "er", "hmm").
    pub drop_fillers: bool,
    /// ASR: capital first letter and a final "." or "?".
    pub punctuate: bool,
    /// ASR: words to repair misrecognitions against (one or two edits away,
    /// or the same with different case: "microsft" -> "Microsoft").
    pub asr_vocabulary: Vec<String>,
}

impl ItnOptions {
    fn to_prolog(&self, asr: bool) -> String {
        let mut items: Vec<String> = Vec::new();
        if asr {
            items.push("asr".into());
        }
        if self.currency_symbols {
            items.push("currency_symbols(true)".into());
        }
        if self.drop_fillers {
            items.push("fillers(drop)".into());
        }
        if self.punctuate {
            items.push("punctuate(true)".into());
        }
        if !self.asr_vocabulary.is_empty() {
            let ws: Vec<String> = self.asr_vocabulary.iter().map(|w| string(w)).collect();
            items.push(format!("asr_vocabulary([{}])", ws.join(",")));
        }
        format!("[{}]", items.join(","))
    }
}

/// A judgement call TN made (see `flag_uncertain`): byte offsets, the text,
/// why, a category such as `ordinal_or_sentence_end`, and `warning` | `info`.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct UncertainSpan {
    pub start: usize,
    pub stop: usize,
    pub text: String,
    pub reason: String,
    pub category: String,
    pub severity: String,
}

impl Options {
    fn to_prolog(&self) -> String {
        let mut items: Vec<String> = Vec::new();
        for (k, v) in [("and_style", &self.and_style), ("date_order", &self.date_order)] {
            if let Some(v) = v.as_deref() {
                assert!(
                    !v.is_empty() && v.chars().all(|c| c.is_ascii_lowercase() || c == '_'),
                    "invalid value for {k}: {v:?}"
                );
                items.push(format!("{k}={v}"));
            }
        }
        for (k, v) in [
            ("spell_acronyms", self.spell_acronyms),
            ("expand_abbreviations", self.expand_abbreviations),
        ] {
            if let Some(v) = v {
                items.push(format!("{k}={v}"));
            }
        }
        if !self.vocabulary.is_empty() {
            let ps: Vec<String> = self.vocabulary.iter().map(|(k, v)| format!("{}-{}", string(k), string(v))).collect();
            items.push(format!("vocabulary=[{}]", ps.join(",")));
        }
        format!("[{}]", items.join(","))
    }
}

/// A byte span of the input with its text (tokens, sentences).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Substring {
    pub start: usize,
    pub stop: usize,
    pub text: String,
}

/// A Prolog engine with the program loaded: runs a goal text that binds
/// `Out` and returns it as text or substrings. [`ScryerEngine`] is the
/// default; `SwiEngine` (feature `swi`) embeds SWI-Prolog.
pub trait Engine {
    /// Loads the program (once per engine; an engine stays on its thread).
    fn load() -> Self
    where
        Self: Sized;
    /// `Out` as text (a char list), or `None` if the goal failed.
    fn text(&mut self, goal: &str) -> Option<String>;
    /// `Out` as a list of `sub/3` terms.
    fn subs(&mut self, goal: &str) -> Vec<Substring>;
    /// `Out` as a list of `span/6` terms.
    fn spans(&mut self, goal: &str) -> Vec<UncertainSpan>;
}

/// The normalizer API over any [`Engine`]. Not `Send`: keep one per
/// thread, or use a [`Pool`].
pub struct Tn<E: Engine> {
    engine: E,
}

/// The normalizer on Scryer Prolog (pure Rust).
pub type Normalizer = Tn<ScryerEngine>;

impl<E: Engine> Default for Tn<E> {
    fn default() -> Self {
        Self::new()
    }
}

impl<E: Engine> Tn<E> {
    /// Loads the program.
    pub fn new() -> Self {
        Self { engine: E::load() }
    }

    /// Written text -> spoken words, default options.
    pub fn normalize(&mut self, text: &str) -> String {
        self.normalize_with(text, &Options::default())
    }

    /// Written text -> spoken words.
    pub fn normalize_with(&mut self, text: &str, options: &Options) -> String {
        let query = format!("en_normalize({}, {}, Out).", options.to_prolog(), string(text));
        self.engine.text(&query).unwrap_or_else(|| text.to_owned())
    }

    /// Spoken words -> written text. Every conversion is checked: normalizing
    /// the result gives the words back.
    pub fn denormalize(&mut self, text: &str) -> String {
        let query = format!("en_itn([], {}, Out).", string(text));
        self.engine.text(&query).unwrap_or_else(|| text.to_owned())
    }

    /// Inverse normalization for speech recognizer output: also colloquial
    /// forms ("half past three", "quarter to five", "a hundred dollars"),
    /// digit by digit phone numbers and digits mixed with words.
    pub fn denormalize_asr(&mut self, text: &str) -> String {
        self.denormalize_asr_with(text, false)
    }

    /// [`denormalize_asr`](Self::denormalize_asr); with `drop_fillers`,
    /// hesitations ("uh", "um") are removed.
    pub fn denormalize_asr_with(&mut self, text: &str, drop_fillers: bool) -> String {
        let opts = if drop_fillers { "[asr,fillers(drop)]" } else { "[asr]" };
        let query = format!("en_itn({}, {}, Out).", opts, string(text));
        self.engine.text(&query).unwrap_or_else(|| text.to_owned())
    }

    /// Inverse normalization with options.
    pub fn denormalize_with(&mut self, text: &str, options: &ItnOptions) -> String {
        let query = format!("en_itn({}, {}, Out).", options.to_prolog(false), string(text));
        self.engine.text(&query).unwrap_or_else(|| text.to_owned())
    }

    /// ASR inverse normalization with every option.
    pub fn denormalize_asr_with_options(&mut self, text: &str, options: &ItnOptions) -> String {
        let query = format!("en_itn({}, {}, Out).", options.to_prolog(true), string(text));
        self.engine.text(&query).unwrap_or_else(|| text.to_owned())
    }

    /// The judgement calls normalization makes on this text (ordinal or
    /// number, month/day order, Dr./St., Roman numerals, ...), with byte offsets.
    pub fn flag_uncertain(&mut self, text: &str) -> Vec<UncertainSpan> {
        self.engine.spans(&format!("en_clean_input({}, Cs), en_flag(Cs, Out).", string(text)))
    }

    /// Tokens (words with their apostrophe suffix, numbers, other
    /// characters), with UTF-8 byte offsets.
    pub fn tokenize(&mut self, text: &str) -> Vec<Substring> {
        self.engine.subs(&format!("en_tokenize_subs({}, Out).", string(text)))
    }

    /// Sentences, with UTF-8 byte offsets.
    pub fn split_sentences(&mut self, text: &str) -> Vec<Substring> {
        self.engine.subs(&format!("en_sentence_subs({}, Out).", string(text)))
    }
}

/// Scryer Prolog with the program loaded.
pub struct ScryerEngine {
    machine: Machine,
}

impl Engine for ScryerEngine {
    fn load() -> Self {
        let mut machine = MachineBuilder::default().build();
        machine.consult_module_string("tr_tn", program());
        // A load error surfaces as an exception on the first query.
        let loaded = machine.run_query("true.").collect::<Vec<_>>().into_iter().next();
        assert!(
            matches!(loaded, Some(Ok(LeafAnswer::True))),
            "en-tn-prolog: the Prolog program did not load: {loaded:?}"
        );
        Self { machine }
    }

    fn text(&mut self, goal: &str) -> Option<String> {
        self.first_out(goal).and_then(|t| term_text(&t))
    }

    fn spans(&mut self, goal: &str) -> Vec<UncertainSpan> {
        self.spans_(goal)
    }

    fn subs(&mut self, goal: &str) -> Vec<Substring> {
        let Some(Term::List(items)) = self.first_out(goal) else { return Vec::new() };
        items
            .iter()
            .filter_map(|t| match t {
                Term::Compound(f, args) if f == "sub" && args.len() == 3 => Some(Substring {
                    start: term_usize(&args[0])?,
                    stop: term_usize(&args[1])?,
                    text: term_text(&args[2])?,
                }),
                _ => None,
            })
            .collect()
    }
}

impl ScryerEngine {
    fn spans_(&mut self, goal: &str) -> Vec<UncertainSpan> {
        let Some(Term::List(items)) = self.first_out(goal) else { return Vec::new() };
        items
            .iter()
            .filter_map(|t| match t {
                Term::Compound(f, a) if f == "span" && a.len() == 6 => Some(UncertainSpan {
                    start: term_usize(&a[0])?,
                    stop: term_usize(&a[1])?,
                    text: term_text(&a[2])?,
                    reason: term_text(&a[3])?,
                    category: term_atom(&a[4])?,
                    severity: term_atom(&a[5])?,
                }),
                _ => None,
            })
            .collect()
    }

    fn first_out(&mut self, query: &str) -> Option<Term> {
        // Errors become failure inside Prolog, and the query is made
        // deterministic and run to completion: Scryer 0.10 can crash when a
        // query is abandoned with choice points left, or ends in an exception.
        let goal = query.trim_end().trim_end_matches('.');
        let query = format!("catch(once(({goal})), _, fail).");
        let mut answers = self.machine.run_query(query);
        let answer = answers.next()?;
        answers.for_each(drop);
        match answer {
            Ok(LeafAnswer::LeafAnswer { bindings, .. }) => bindings.get("Out").cloned(),
            _ => None,
        }
    }
}

fn term_text(t: &Term) -> Option<String> {
    match t {
        Term::String(s) => Some(s.clone()),
        Term::List(items) if items.is_empty() => Some(String::new()),
        Term::Atom(a) if a == "[]" => Some(String::new()),
        Term::List(items) => items
            .iter()
            .map(|i| match i {
                Term::Atom(a) if a.chars().count() == 1 => a.chars().next(),
                _ => None,
            })
            .collect(),
        _ => None,
    }
}

fn term_atom(t: &Term) -> Option<String> {
    match t {
        Term::Atom(a) => Some(a.clone()),
        _ => None,
    }
}

fn term_usize(t: &Term) -> Option<usize> {
    match t {
        Term::Integer(i) => i.to_string().parse().ok(),
        _ => None,
    }
}

/// The whole program: prelude and the sources without their SWI headers.
#[doc(hidden)]
pub fn program() -> String {
    let mut p = String::from(SCRYER_PRELUDE);
    for (_, src) in SOURCES {
        p.push_str(&strip_swi_header(src));
        p.push('\n');
    }
    p
}

/// Drops every block between `%% BEGIN SWI HEADER` and `%% END SWI HEADER`.
fn strip_swi_header(src: &str) -> String {
    let mut out = String::with_capacity(src.len());
    let mut skipping = false;
    for line in src.lines() {
        if line.starts_with("%% BEGIN SWI HEADER") {
            skipping = true;
        } else if line.starts_with("%% END SWI HEADER") {
            skipping = false;
        } else if !skipping {
            out.push_str(line);
            out.push('\n');
        }
    }
    out
}

fn string(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 2);
    out.push('"');
    for c in s.chars() {
        match c {
            '\\' => out.push_str("\\\\"),
            '"' => out.push_str("\\\""),
            '\n' => out.push_str("\\n"),
            '\t' => out.push_str("\\t"),
            '\r' => out.push_str("\\r"),
            c if (c as u32) < 0x20 => out.push_str(&format!("\\x{:x}\\", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn header_blocks_are_removed() {
        let src = "%% BEGIN SWI HEADER\n:- module(x, []).\n%% END SWI HEADER\nfoo.\n";
        assert_eq!(strip_swi_header(src), "foo.\n");
    }

    #[test]
    fn options_render_as_a_prolog_list() {
        let o = Options {
            and_style: Some("uk".into()),
            spell_acronyms: Some(false),
            vocabulary: vec![("Huawei".into(), "wah way".into())],
            ..Options::default()
        };
        assert_eq!(o.to_prolog(), r#"[and_style=uk,spell_acronyms=false,vocabulary=["Huawei"-"wah way"]]"#);
        let i = ItnOptions { punctuate: true, asr_vocabulary: vec!["Microsoft".into()], ..ItnOptions::default() };
        assert_eq!(i.to_prolog(true), r#"[asr,punctuate(true),asr_vocabulary(["Microsoft"])]"#);
    }
}
