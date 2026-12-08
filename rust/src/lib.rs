//! Code-switched text normalization: Ukrainian, Russian, Turkish, English and
//! Polish in one text. The text is cut into stretches of one language
//! (`mix_lang.pl`), every stretch goes to that language's normalizer, and
//! the results are put back between the original spaces. TN, ITN, the ITN
//! mode for speech recognizer output, `flag_uncertain` and a tokenizer and
//! sentence splitter, all written in Prolog.
//!
//! Default backend: Scryer Prolog (pure Rust), one machine per language,
//! loaded on first use. Feature `swi`: one embedded SWI-Prolog with every
//! language ([`SwiMix`]).
//!
//! ```no_run
//! use mix_tn_prolog::Mix;
//! let mut tn = Mix::new();
//! assert_eq!(tn.normalize("Встреча в 14:30, then at 7 pm."), "Встреча в четырнадцать тридцать, then at seven p m.");
//! assert_eq!(tn.denormalize("mam spotkanie o piętnastej потом поеду домой"), "mam spotkanie o 15:00 потом поеду домой");
//! ```

use scryer_prolog::{LeafAnswer, Machine, MachineBuilder, Term};
use std::collections::BTreeMap;

mod pool;
#[cfg(feature = "python")]
mod python;
#[cfg(feature = "swi")]
mod swi;
pub use pool::{MixPool, Pool};
#[cfg(feature = "swi")]
pub use swi::{SwiBackend, SwiMix, SwiMixPool};

/// The languages.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum Lang {
    Uk,
    Ru,
    Tr,
    En,
    Pl,
}

impl Lang {
    pub const ALL: [Lang; 5] = [Lang::Uk, Lang::Ru, Lang::Tr, Lang::En, Lang::Pl];

    /// "uk", "ru", "tr", "en", "pl".
    pub fn code(self) -> &'static str {
        match self {
            Lang::Uk => "uk",
            Lang::Ru => "ru",
            Lang::Tr => "tr",
            Lang::En => "en",
            Lang::Pl => "pl",
        }
    }

    pub fn from_code(s: &str) -> Option<Lang> {
        Lang::ALL.into_iter().find(|l| l.code() == s)
    }

    fn index(self) -> usize {
        self as usize
    }
}

/// Options. `languages` empty means all five.
#[derive(Clone, Debug, Default)]
pub struct MixOptions {
    /// The languages that may occur; fewer is more accurate. Empty: all.
    pub languages: Vec<Lang>,
    /// For text with no evidence (default: the first language).
    pub default_language: Option<Lang>,
    /// `switch` (default): Latin words inside Cyrillic text are their own
    /// stretch; `host`: a word or two stay in the Cyrillic language, whose
    /// lexicon reads them ("Google" -> "гугл").
    pub foreign_words: Option<String>,
    /// Options for one language's normalizer, as in that crate: key = value,
    /// with values `true`, `false` or a snake_case word, e.g.
    /// `(Lang::Ru, vec![("range_style".into(), "from_to".into())])`.
    pub language_options: BTreeMap<Lang, Vec<(String, String)>>,
}

/// Inverse normalization options (ASR mode).
#[derive(Clone, Debug, Default)]
pub struct ItnOptions {
    /// Remove hesitations of every language ("um", "yyy", "ээ", "е-е", "ııı").
    pub drop_fillers: bool,
    /// Capital first letter and a final "." or "?" (question words of the
    /// first stretch's language).
    pub punctuate: bool,
    /// Words to repair misrecognitions against (ru, tr, en, pl).
    pub asr_vocabulary: Vec<String>,
}

fn check_value(k: &str, v: &str) {
    assert!(
        !v.is_empty() && v.chars().all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '_'),
        "invalid value for {k}: {v:?}"
    );
    assert!(!k.is_empty() && k.chars().all(|c| c.is_ascii_lowercase() || c == '_'), "invalid option name {k:?}");
}

impl MixOptions {
    /// Only these languages.
    pub fn languages(langs: &[Lang]) -> Self {
        MixOptions { languages: langs.to_vec(), ..MixOptions::default() }
    }

    fn langs(&self) -> Vec<Lang> {
        if self.languages.is_empty() {
            Lang::ALL.to_vec()
        } else {
            self.languages.clone()
        }
    }

    fn default_lang(&self) -> Lang {
        let ls = self.langs();
        match self.default_language {
            Some(d) if ls.contains(&d) => d,
            _ => ls[0],
        }
    }

    fn lang_list(&self, l: Lang) -> String {
        let items: Vec<String> = self
            .language_options
            .get(&l)
            .map(|v| {
                v.iter()
                    .map(|(k, v)| {
                        check_value(k, v);
                        format!("{k}={v}")
                    })
                    .collect()
            })
            .unwrap_or_default();
        format!("[{}]", items.join(","))
    }

    /// The options as a Prolog list (mix options and every language's).
    pub fn to_prolog(&self) -> String {
        let mut items = Vec::new();
        let ls: Vec<&str> = self.langs().iter().map(|l| l.code()).collect();
        items.push(format!("languages=[{}]", ls.join(",")));
        items.push(format!("default_language={}", self.default_lang().code()));
        if let Some(f) = &self.foreign_words {
            check_value("foreign_words", f);
            items.push(format!("foreign_words={f}"));
        }
        for l in self.language_options.keys() {
            items.push(format!("{}={}", l.code(), self.lang_list(*l)));
        }
        format!("[{}]", items.join(","))
    }
}

impl ItnOptions {
    fn vocab_item(&self) -> Option<String> {
        (!self.asr_vocabulary.is_empty()).then(|| {
            let ws: Vec<String> = self.asr_vocabulary.iter().map(|w| string(w)).collect();
            format!("asr_vocabulary([{}])", ws.join(","))
        })
    }
}

/// A stretch of one language.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Segment {
    pub start: usize,
    pub stop: usize,
    pub text: String,
    pub language: Lang,
    /// Some word of the stretch points to the language on its own (false:
    /// the language came from the context or the default).
    pub evidence: bool,
}

/// A piece of the text: a stretch, or the spaces between two stretches.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Piece {
    Segment(Segment),
    Gap { start: usize, stop: usize, text: String },
}

/// A judgement call (see `flag_uncertain`): UTF-8 byte offsets in the whole text.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct UncertainSpan {
    pub start: usize,
    pub stop: usize,
    pub text: String,
    pub reason: String,
    pub category: String,
    pub severity: String,
}

/// A byte span of the input with its text (tokens, sentences).
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Substring {
    pub start: usize,
    pub stop: usize,
    pub text: String,
}

/// What a backend does: the router and the five languages.
pub trait Backend {
    fn load() -> Self
    where
        Self: Sized;
    /// The pieces of the text (mix_lang.pl).
    fn pieces(&mut self, opts: &MixOptions, text: &str) -> Vec<Piece>;
    fn normalize(&mut self, opts: &MixOptions, text: &str) -> String;
    fn denormalize(&mut self, opts: &MixOptions, text: &str, asr: Option<&ItnOptions>) -> String;
    fn flag_uncertain(&mut self, opts: &MixOptions, text: &str) -> Vec<UncertainSpan>;
    fn tokenize(&mut self, text: &str) -> Vec<Substring>;
    fn split_sentences(&mut self, text: &str) -> Vec<Substring>;
}

/// The normalizer over a backend. Not `Send`: one per thread, or a [`Pool`].
pub struct Tn<B: Backend> {
    backend: B,
}

/// The normalizer on Scryer Prolog.
pub type Mix = Tn<ScryerBackend>;

impl<B: Backend> Default for Tn<B> {
    fn default() -> Self {
        Self::new()
    }
}

impl<B: Backend> Tn<B> {
    pub fn new() -> Self {
        Self { backend: B::load() }
    }

    /// Written text -> spoken words, all languages, default options.
    pub fn normalize(&mut self, text: &str) -> String {
        self.backend.normalize(&MixOptions::default(), text)
    }

    pub fn normalize_with(&mut self, text: &str, options: &MixOptions) -> String {
        self.backend.normalize(options, text)
    }

    /// Spoken words -> written text, every conversion checked by its language's TN.
    pub fn denormalize(&mut self, text: &str) -> String {
        self.backend.denormalize(&MixOptions::default(), text, None)
    }

    pub fn denormalize_with(&mut self, text: &str, options: &MixOptions) -> String {
        self.backend.denormalize(options, text, None)
    }

    /// ITN for speech recognizer output (each language's ASR mode).
    pub fn denormalize_asr(&mut self, text: &str) -> String {
        self.backend.denormalize(&MixOptions::default(), text, Some(&ItnOptions::default()))
    }

    pub fn denormalize_asr_with(&mut self, text: &str, options: &MixOptions, itn: &ItnOptions) -> String {
        self.backend.denormalize(options, text, Some(itn))
    }

    /// Every language's judgement calls, in the whole text's byte offsets, and
    /// a `language_guess` span for each stretch whose language came from the context.
    pub fn flag_uncertain(&mut self, text: &str) -> Vec<UncertainSpan> {
        self.backend.flag_uncertain(&MixOptions::default(), text)
    }

    pub fn flag_uncertain_with(&mut self, text: &str, options: &MixOptions) -> Vec<UncertainSpan> {
        self.backend.flag_uncertain(options, text)
    }

    /// The stretches of one language.
    pub fn segments(&mut self, text: &str) -> Vec<Segment> {
        self.segments_with(text, &MixOptions::default())
    }

    pub fn segments_with(&mut self, text: &str, options: &MixOptions) -> Vec<Segment> {
        self.backend
            .pieces(options, text)
            .into_iter()
            .filter_map(|p| match p {
                Piece::Segment(s) => Some(s),
                Piece::Gap { .. } => None,
            })
            .collect()
    }

    /// Stretches and the spaces between them.
    pub fn pieces(&mut self, text: &str, options: &MixOptions) -> Vec<Piece> {
        self.backend.pieces(options, text)
    }

    /// Words, numbers and other characters, with UTF-8 byte offsets.
    pub fn tokenize(&mut self, text: &str) -> Vec<Substring> {
        self.backend.tokenize(text)
    }

    /// Sentences, with UTF-8 byte offsets.
    pub fn split_sentences(&mut self, text: &str) -> Vec<Substring> {
        self.backend.split_sentences(text)
    }
}

// ---------------------------------------------------------------------------
// Pieces as text (both backends): Kind Lang Start Stop Evidence Text
// separated by U+001F, records by U+001E.
// ---------------------------------------------------------------------------

fn decode_pieces(s: &str) -> Vec<Piece> {
    s.split('\u{1e}')
        .filter(|r| !r.is_empty())
        .filter_map(|r| {
            let f: Vec<&str> = r.splitn(6, '\u{1f}').collect();
            if f.len() != 6 {
                return None;
            }
            let (start, stop) = (f[2].parse().ok()?, f[3].parse().ok()?);
            match f[0] {
                "s" => Some(Piece::Segment(Segment {
                    start,
                    stop,
                    text: f[5].to_owned(),
                    language: Lang::from_code(f[1])?,
                    evidence: f[4] == "t",
                })),
                _ => Some(Piece::Gap { start, stop, text: f[5].to_owned() }),
            }
        })
        .collect()
}

// ---------------------------------------------------------------------------
// Scryer: the router and one machine per language
// ---------------------------------------------------------------------------

const ROUTER_PRELUDE: &str = r#"
:- use_module(library(lists)).
:- use_module(library(between)).
:- use_module(library(iso_ext)).

last([X], X) :- !.
last([_|T], X) :- last(T, X).
"#;

/// A Scryer machine with the router (mix_lang.pl).
struct Router {
    machine: Machine,
}

impl Router {
    fn load() -> Self {
        let mut machine = MachineBuilder::default().build();
        let mut p = String::from(ROUTER_PRELUDE);
        p.push_str(&strip_swi_header(include_str!("../../mix_lang.pl")));
        machine.consult_module_string("mix_lang", p);
        let loaded = machine.run_query("true.").collect::<Vec<_>>().into_iter().next();
        assert!(matches!(loaded, Some(Ok(LeafAnswer::True))), "mix-tn-prolog: the router did not load: {loaded:?}");
        Self { machine }
    }

    fn text(&mut self, goal: &str) -> Option<String> {
        let query = format!("catch(once(({goal})), _, fail).");
        let mut answers = self.machine.run_query(query);
        let answer = answers.next()?;
        answers.for_each(drop);
        match answer {
            Ok(LeafAnswer::LeafAnswer { bindings, .. }) => bindings.get("Out").and_then(term_text),
            _ => None,
        }
    }

    fn subs(&mut self, goal: &str) -> Vec<Substring> {
        let query = format!("catch(once(({goal})), _, fail).");
        let mut answers = self.machine.run_query(query);
        let Some(answer) = answers.next() else { return Vec::new() };
        answers.for_each(drop);
        let Ok(LeafAnswer::LeafAnswer { bindings, .. }) = answer else { return Vec::new() };
        let Some(Term::List(items)) = bindings.get("Out") else { return Vec::new() };
        items
            .iter()
            .filter_map(|t| match t {
                Term::Compound(f, a) if f == "sub" && a.len() == 3 => Some(Substring {
                    start: term_usize(&a[0])?,
                    stop: term_usize(&a[1])?,
                    text: term_text(&a[2])?,
                }),
                _ => None,
            })
            .collect()
    }
}

/// One language's Scryer machine (that crate's engine).
enum LangMachine {
    Uk(uk_tn_prolog::ScryerEngine),
    Ru(ru_tn_prolog::ScryerEngine),
    Tr(tr_tn_prolog::ScryerEngine),
    En(en_tn_prolog::ScryerEngine),
    Pl(pl_tn_prolog::ScryerEngine),
}

macro_rules! conv_spans {
    ($v:expr) => {
        $v.into_iter()
            .map(|s| UncertainSpan {
                start: s.start,
                stop: s.stop,
                text: s.text,
                reason: s.reason,
                category: s.category,
                severity: s.severity,
            })
            .collect()
    };
}

impl LangMachine {
    fn load(l: Lang) -> Self {
        match l {
            Lang::Uk => LangMachine::Uk(<uk_tn_prolog::ScryerEngine as uk_tn_prolog::Engine>::load()),
            Lang::Ru => LangMachine::Ru(<ru_tn_prolog::ScryerEngine as ru_tn_prolog::Engine>::load()),
            Lang::Tr => LangMachine::Tr(<tr_tn_prolog::ScryerEngine as tr_tn_prolog::Engine>::load()),
            Lang::En => LangMachine::En(<en_tn_prolog::ScryerEngine as en_tn_prolog::Engine>::load()),
            Lang::Pl => LangMachine::Pl(<pl_tn_prolog::ScryerEngine as pl_tn_prolog::Engine>::load()),
        }
    }

    fn text(&mut self, goal: &str) -> Option<String> {
        match self {
            LangMachine::Uk(e) => uk_tn_prolog::Engine::text(e, goal),
            LangMachine::Ru(e) => ru_tn_prolog::Engine::text(e, goal),
            LangMachine::Tr(e) => tr_tn_prolog::Engine::text(e, goal),
            LangMachine::En(e) => en_tn_prolog::Engine::text(e, goal),
            LangMachine::Pl(e) => pl_tn_prolog::Engine::text(e, goal),
        }
    }

    fn spans(&mut self, goal: &str) -> Vec<UncertainSpan> {
        match self {
            LangMachine::Uk(e) => conv_spans!(uk_tn_prolog::Engine::spans(e, goal)),
            LangMachine::Ru(e) => conv_spans!(ru_tn_prolog::Engine::spans(e, goal)),
            LangMachine::Tr(e) => conv_spans!(tr_tn_prolog::Engine::spans(e, goal)),
            LangMachine::En(e) => conv_spans!(en_tn_prolog::Engine::spans(e, goal)),
            LangMachine::Pl(e) => conv_spans!(pl_tn_prolog::Engine::spans(e, goal)),
        }
    }
}

/// The goals of one language (each runs in that language's own machine).
fn tn_goal(l: Lang, opts: &str, text: &str) -> String {
    let t = string(text);
    match l {
        Lang::Uk => format!("preset_options(default, P), append({opts}, P, O2), tn_normalize(O2, {t}, Out)"),
        _ => format!("{}_normalize({opts}, {t}, Out)", l.code()),
    }
}

fn itn_goal(l: Lang, asr: Option<&ItnOptions>, text: &str) -> String {
    let t = string(text);
    match (l, asr) {
        (Lang::Uk, None) => format!("itn_chars({t}, Out)"),
        (Lang::Uk, Some(_)) => format!("itn_asr_chars([], {t}, Out)"),
        (_, None) => format!("{}_itn([], {t}, Out)", l.code()),
        (_, Some(o)) => match o.vocab_item() {
            Some(v) => format!("{}_itn([asr,{v}], {t}, Out)", l.code()),
            None => format!("{}_itn([asr], {t}, Out)", l.code()),
        },
    }
}

fn flag_goal(l: Lang, text: &str) -> String {
    let t = string(text);
    match l {
        Lang::Uk => format!("flag_uncertain(none, {t}, Out)"),
        _ => format!("{c}_clean_input({t}, Cs), {c}_flag(Cs, Out)", c = l.code()),
    }
}

/// The router and the five languages on Scryer; a language's machine is
/// loaded the first time a stretch of it comes.
pub struct ScryerBackend {
    router: Router,
    langs: [Option<LangMachine>; 5],
}

impl ScryerBackend {
    fn lang(&mut self, l: Lang) -> &mut LangMachine {
        self.langs[l.index()].get_or_insert_with(|| LangMachine::load(l))
    }

    /// Loads every language now instead of on first use.
    pub fn load_all(&mut self) {
        for l in Lang::ALL {
            self.lang(l);
        }
    }
}

impl Backend for ScryerBackend {
    fn load() -> Self {
        Self { router: Router::load(), langs: [None, None, None, None, None] }
    }

    fn pieces(&mut self, opts: &MixOptions, text: &str) -> Vec<Piece> {
        let goal = format!("mx_segments_text({}, {}, Out)", opts.to_prolog(), string(text));
        self.router.text(&goal).map(|s| decode_pieces(&s)).unwrap_or_default()
    }

    fn normalize(&mut self, opts: &MixOptions, text: &str) -> String {
        let pieces = self.pieces(opts, text);
        if pieces.is_empty() {
            return text.to_owned();
        }
        let mut out = String::new();
        for p in pieces {
            match p {
                Piece::Gap { text, .. } => out.push_str(&text),
                Piece::Segment(s) => {
                    let goal = tn_goal(s.language, &opts.lang_list(s.language), &s.text);
                    out.push_str(&self.lang(s.language).text(&goal).unwrap_or(s.text));
                }
            }
        }
        out
    }

    fn denormalize(&mut self, opts: &MixOptions, text: &str, asr: Option<&ItnOptions>) -> String {
        let dropped;
        let text = match asr {
            Some(o) if o.drop_fillers => {
                dropped = self.router.text(&format!("mx_drop_fillers({}, Out)", string(text))).unwrap_or_else(|| text.to_owned());
                dropped.as_str()
            }
            _ => text,
        };
        let pieces = self.pieces(opts, text);
        if pieces.is_empty() && !text.is_empty() {
            return text.to_owned();
        }
        let mut out = String::new();
        let mut first = None;
        for p in pieces {
            match p {
                Piece::Gap { text, .. } => out.push_str(&text),
                Piece::Segment(s) => {
                    first.get_or_insert(s.language);
                    let goal = itn_goal(s.language, asr, &s.text);
                    out.push_str(&self.lang(s.language).text(&goal).unwrap_or(s.text));
                }
            }
        }
        if let Some(o) = asr {
            if o.punctuate {
                let l = first.unwrap_or_else(|| opts.default_lang());
                if let Some(p) = self.router.text(&format!("mx_punctuate({}, {}, Out)", l.code(), string(&out))) {
                    out = p;
                }
            }
        }
        out
    }

    fn flag_uncertain(&mut self, opts: &MixOptions, text: &str) -> Vec<UncertainSpan> {
        let mut out = Vec::new();
        for p in self.pieces(opts, text) {
            let Piece::Segment(s) = p else { continue };
            if !s.evidence {
                out.push(UncertainSpan {
                    start: s.start,
                    stop: s.stop,
                    text: s.text.clone(),
                    reason: format!("language chosen from the context: {}", s.language.code()),
                    category: "language_guess".into(),
                    severity: "info".into(),
                });
            }
            let goal = flag_goal(s.language, &s.text);
            for mut sp in self.lang(s.language).spans(&goal) {
                sp.start += s.start;
                sp.stop += s.start;
                out.push(sp);
            }
        }
        out
    }

    fn tokenize(&mut self, text: &str) -> Vec<Substring> {
        self.router.subs(&format!("mx_tokenize_subs({}, Out)", string(text)))
    }

    fn split_sentences(&mut self, text: &str) -> Vec<Substring> {
        self.router.subs(&format!("mx_sentence_subs({}, Out)", string(text)))
    }
}

// ---------------------------------------------------------------------------
// helpers
// ---------------------------------------------------------------------------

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

fn term_usize(t: &Term) -> Option<usize> {
    match t {
        Term::Integer(i) => i.to_string().parse().ok(),
        _ => None,
    }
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

/// A Prolog double-quoted string (a char list under `double_quotes=chars`).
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
    fn options_render() {
        let mut o = MixOptions::languages(&[Lang::Ru, Lang::En]);
        o.language_options.insert(Lang::Ru, vec![("range_style".into(), "from_to".into())]);
        assert_eq!(o.to_prolog(), "[languages=[ru,en],default_language=ru,ru=[range_style=from_to]]");
        let i = ItnOptions { asr_vocabulary: vec!["Kraków".into()], ..ItnOptions::default() };
        assert_eq!(itn_goal(Lang::Pl, Some(&i), "x"), r#"pl_itn([asr,asr_vocabulary(["Kraków"])], "x", Out)"#);
    }

    #[test]
    fn pieces_decode() {
        let s = "s\u{1f}ru\u{1f}0\u{1f}5\u{1f}t\u{1f}abc\u{1f}d\u{1e}g\u{1f}-\u{1f}5\u{1f}6\u{1f}f\u{1f} \u{1e}";
        let p = decode_pieces(s);
        assert_eq!(p.len(), 2);
        assert!(matches!(&p[0], Piece::Segment(s) if s.text == "abc\u{1f}d" && s.language == Lang::Ru && s.evidence));
    }
}
