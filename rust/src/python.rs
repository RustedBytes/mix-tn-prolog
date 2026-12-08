//! Python bindings (feature `python`).
//!
//! ```python
//! import mix_tn_prolog as mix
//! n = mix.Normalizer()                                   # mix.Normalizer(engine="swi") with the SWI wheel
//! n.normalize("Встреча в 14:30, then at 7 pm.")          # 'Встреча в четырнадцать тридцать, then at seven p m.'
//! n.normalize("5-7 кг", ru={"range_style": "from_to"})   # options for one language
//! n.denormalize_asr("mam spotkanie o piętnastej потом поеду домой", punctuate=True)
//! n.segments("I paid 100 złotych za bilet.")             # [{'language': 'en', ...}, {'language': 'pl', ...}]
//! mix.Normalizer(languages=["ru", "en"])                 # only these languages may occur
//! ```

use crate::{ItnOptions, Lang, MixOptions, Piece};
use pyo3::exceptions::PyValueError;
use pyo3::prelude::*;
use pyo3::types::{PyDict, PyList};

enum Backend {
    Scryer(crate::Mix),
    #[cfg(feature = "swi")]
    Swi(crate::SwiMix),
}

macro_rules! with_tn {
    ($b:expr, $tn:ident => $e:expr) => {
        match $b {
            Backend::Scryer($tn) => $e,
            #[cfg(feature = "swi")]
            Backend::Swi($tn) => $e,
        }
    };
}

fn lang(s: &str) -> PyResult<Lang> {
    Lang::from_code(s).ok_or_else(|| PyValueError::new_err(format!("unknown language {s:?} (uk, ru, tr, en, pl)")))
}

fn valid(s: &str) -> bool {
    !s.is_empty() && s.chars().all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '_')
}

/// The mix options of a normalizer, plus per-language option dicts of a call.
fn make_options(base: &MixOptions, kwargs: Option<&Bound<'_, PyDict>>) -> PyResult<MixOptions> {
    let mut o = base.clone();
    if let Some(d) = kwargs {
        for (k, v) in d.iter() {
            let k: String = k.extract()?;
            let l = lang(&k)?;
            let d: Bound<'_, PyDict> = v.downcast_into().map_err(|_| PyValueError::new_err(format!("{k}= takes a dict")))?;
            let mut items = Vec::new();
            for (ok, ov) in d.iter() {
                let ok: String = ok.extract()?;
                let ov: String = if let Ok(b) = ov.extract::<bool>() { b.to_string() } else { ov.extract()? };
                if !valid(&ok) || !valid(&ov) {
                    return Err(PyValueError::new_err(format!("invalid option {k}.{ok}={ov:?}")));
                }
                items.push((ok, ov));
            }
            o.language_options.insert(l, items);
        }
    }
    Ok(o)
}

fn base_options(languages: Option<Vec<String>>, default_language: Option<String>, foreign_words: Option<String>) -> PyResult<MixOptions> {
    let mut o = MixOptions::default();
    if let Some(ls) = languages {
        o.languages = ls.iter().map(|s| lang(s)).collect::<PyResult<_>>()?;
    }
    if let Some(d) = default_language {
        o.default_language = Some(lang(&d)?);
    }
    if let Some(f) = foreign_words {
        if f != "switch" && f != "host" {
            return Err(PyValueError::new_err("foreign_words is \"switch\" or \"host\""));
        }
        o.foreign_words = Some(f);
    }
    Ok(o)
}

/// Normalizer(engine="scryer", languages=None, default_language=None, foreign_words=None)
#[pyclass(unsendable)]
struct Normalizer {
    tn: Backend,
    options: MixOptions,
}

#[pymethods]
impl Normalizer {
    #[new]
    #[pyo3(signature = (engine = "scryer", languages = None, default_language = None, foreign_words = None))]
    fn new(engine: &str, languages: Option<Vec<String>>, default_language: Option<String>, foreign_words: Option<String>) -> PyResult<Self> {
        let options = base_options(languages, default_language, foreign_words)?;
        let tn = match engine {
            "scryer" => Backend::Scryer(crate::Mix::new()),
            #[cfg(feature = "swi")]
            "swi" => Backend::Swi(crate::SwiMix::new()),
            _ => {
                let have = if cfg!(feature = "swi") { "scryer, swi" } else { "scryer" };
                return Err(PyValueError::new_err(format!("unknown or unavailable engine {engine:?} (this build has: {have})")));
            }
        };
        Ok(Self { tn, options })
    }

    /// normalize(text, uk=None, ru=None, tr=None, en=None, pl=None) -> str: each
    /// language keyword takes a dict of that language's options.
    #[pyo3(signature = (text, **languages))]
    fn normalize(&mut self, text: &str, languages: Option<&Bound<'_, PyDict>>) -> PyResult<String> {
        let o = make_options(&self.options, languages)?;
        Ok(with_tn!(&mut self.tn, tn => tn.normalize_with(text, &o)))
    }

    /// denormalize(text) -> str: spoken words back to written form.
    fn denormalize(&mut self, text: &str) -> String {
        let o = self.options.clone();
        with_tn!(&mut self.tn, tn => tn.denormalize_with(text, &o))
    }

    /// denormalize_asr(text, drop_fillers=False, punctuate=False, asr_vocabulary=None) -> str
    #[pyo3(signature = (text, drop_fillers = false, punctuate = false, asr_vocabulary = None))]
    fn denormalize_asr(&mut self, text: &str, drop_fillers: bool, punctuate: bool, asr_vocabulary: Option<Vec<String>>) -> String {
        let i = ItnOptions { drop_fillers, punctuate, asr_vocabulary: asr_vocabulary.unwrap_or_default() };
        let o = self.options.clone();
        with_tn!(&mut self.tn, tn => tn.denormalize_asr_with(text, &o, &i))
    }

    /// flag_uncertain(text) -> list of dicts (start, stop, text, reason, category, severity).
    fn flag_uncertain<'py>(&mut self, py: Python<'py>, text: &str) -> PyResult<Bound<'py, PyList>> {
        let o = self.options.clone();
        let spans = with_tn!(&mut self.tn, tn => tn.flag_uncertain_with(text, &o));
        let out = PyList::empty(py);
        for s in spans {
            let d = PyDict::new(py);
            d.set_item("start", s.start)?;
            d.set_item("stop", s.stop)?;
            d.set_item("text", s.text)?;
            d.set_item("reason", s.reason)?;
            d.set_item("category", s.category)?;
            d.set_item("severity", s.severity)?;
            out.append(d)?;
        }
        Ok(out)
    }

    /// segments(text, gaps=False) -> list of dicts (start, stop, text, language,
    /// evidence); with gaps=True also the spaces between stretches (language None).
    #[pyo3(signature = (text, gaps = false))]
    fn segments<'py>(&mut self, py: Python<'py>, text: &str, gaps: bool) -> PyResult<Bound<'py, PyList>> {
        let o = self.options.clone();
        let pieces = with_tn!(&mut self.tn, tn => tn.pieces(text, &o));
        let out = PyList::empty(py);
        for p in pieces {
            let d = PyDict::new(py);
            match p {
                Piece::Segment(s) => {
                    d.set_item("start", s.start)?;
                    d.set_item("stop", s.stop)?;
                    d.set_item("text", s.text)?;
                    d.set_item("language", s.language.code())?;
                    d.set_item("evidence", s.evidence)?;
                }
                Piece::Gap { start, stop, text } => {
                    if !gaps {
                        continue;
                    }
                    d.set_item("start", start)?;
                    d.set_item("stop", stop)?;
                    d.set_item("text", text)?;
                    d.set_item("language", py.None())?;
                    d.set_item("evidence", false)?;
                }
            }
            out.append(d)?;
        }
        Ok(out)
    }

    /// tokenize(text) -> list of (start, stop, text)
    fn tokenize(&mut self, text: &str) -> Vec<(usize, usize, String)> {
        with_tn!(&mut self.tn, tn => tn.tokenize(text)).into_iter().map(|s| (s.start, s.stop, s.text)).collect()
    }

    /// split_sentences(text) -> list of (start, stop, text)
    fn split_sentences(&mut self, text: &str) -> Vec<(usize, usize, String)> {
        with_tn!(&mut self.tn, tn => tn.split_sentences(text)).into_iter().map(|s| (s.start, s.stop, s.text)).collect()
    }
}

enum PoolBackend {
    Scryer(crate::MixPool),
    #[cfg(feature = "swi")]
    Swi(crate::SwiMixPool),
}

macro_rules! with_pool {
    ($b:expr, $p:ident => $e:expr) => {
        match $b {
            PoolBackend::Scryer($p) => $e,
            #[cfg(feature = "swi")]
            PoolBackend::Swi($p) => $e,
        }
    };
}

/// Pool(threads=0, engine="scryer", languages=None, default_language=None, foreign_words=None):
/// batches in parallel (threads=0: one per CPU). The GIL is released while it works.
#[pyclass]
struct Pool {
    pool: PoolBackend,
    options: MixOptions,
}

#[pymethods]
impl Pool {
    #[new]
    #[pyo3(signature = (threads = 0, engine = "scryer", languages = None, default_language = None, foreign_words = None))]
    fn new(threads: usize, engine: &str, languages: Option<Vec<String>>, default_language: Option<String>, foreign_words: Option<String>) -> PyResult<Self> {
        let options = base_options(languages, default_language, foreign_words)?;
        let n = if threads == 0 { std::thread::available_parallelism().map(|n| n.get()).unwrap_or(1) } else { threads };
        let pool = match engine {
            "scryer" => PoolBackend::Scryer(crate::MixPool::new(n)),
            #[cfg(feature = "swi")]
            "swi" => PoolBackend::Swi(crate::SwiMixPool::new(n)),
            _ => return Err(PyValueError::new_err(format!("unknown or unavailable engine {engine:?}"))),
        };
        Ok(Self { pool, options })
    }

    #[pyo3(signature = (texts, **languages))]
    fn normalize_batch(&self, py: Python<'_>, texts: Vec<String>, languages: Option<&Bound<'_, PyDict>>) -> PyResult<Vec<String>> {
        let o = make_options(&self.options, languages)?;
        Ok(py.allow_threads(|| with_pool!(&self.pool, p => p.normalize_batch(&texts, &o))))
    }

    fn denormalize_batch(&self, py: Python<'_>, texts: Vec<String>) -> Vec<String> {
        let o = self.options.clone();
        py.allow_threads(|| with_pool!(&self.pool, p => p.denormalize_batch(&texts, &o)))
    }

    #[pyo3(signature = (texts, drop_fillers = false, punctuate = false, asr_vocabulary = None))]
    fn denormalize_asr_batch(&self, py: Python<'_>, texts: Vec<String>, drop_fillers: bool, punctuate: bool, asr_vocabulary: Option<Vec<String>>) -> Vec<String> {
        let i = ItnOptions { drop_fillers, punctuate, asr_vocabulary: asr_vocabulary.unwrap_or_default() };
        let o = self.options.clone();
        py.allow_threads(|| with_pool!(&self.pool, p => p.denormalize_asr_batch(&texts, &o, &i)))
    }
}

#[pymodule]
fn mix_tn_prolog(m: &Bound<'_, PyModule>) -> PyResult<()> {
    m.add_class::<Normalizer>()?;
    m.add_class::<Pool>()?;
    Ok(())
}
