//! Python bindings (feature `python`).
//!
//! ```python
//! import tr_tn_prolog as tn
//! n = tn.Normalizer()
//! n.normalize("2024'te 5 kg aldım.")            # 'iki bin yirmi dörtte beş kilogram aldım.'
//! n.normalize("5-6 kişi", range_style="ile")    # 'beş ile altı kişi'
//! n.denormalize("saat on dört otuzda")          # 'saat 14:30'da'
//! n.denormalize_asr("dokuzu çeyrek geçe")       # '9:15\'te'
//! n.denormalize_asr("geliyor musun", punctuate=True)   # 'Geliyor musun?'
//! n.flag_uncertain("Sayfa 5. Sonra")            # [{'start': 6, 'stop': 8, 'category': 'ordinal_or_sentence_end', ...}]
//! n.tokenize("Ankara'da 5 kg."), n.split_sentences("Merhaba. Nasılsın?")
//! ```
//!
//! A Normalizer owns a Prolog machine and must stay on the thread that made it.

use crate::{ItnOptions, Options};
use pyo3::exceptions::PyValueError;
use pyo3::prelude::*;
use pyo3::types::{PyDict, PyList};
use std::collections::BTreeMap;

fn options(kwargs: Option<&Bound<'_, PyDict>>) -> PyResult<Options> {
    let mut o = Options::default();
    let Some(kwargs) = kwargs else { return Ok(o) };
    for (k, v) in kwargs.iter() {
        let k: String = k.extract()?;
        match k.as_str() {
            "spell_acronyms" => o.spell_acronyms = Some(v.extract()?),
            "expand_abbreviations" => o.expand_abbreviations = Some(v.extract()?),
            "foreign_words" => o.foreign_words = Some(v.extract()?),
            "vocabulary" => {
                let m: BTreeMap<String, String> = v.extract()?;
                o.vocabulary = m.into_iter().collect();
            }
            "range_style" | "letters" | "currency_style" => {
                let s: String = v.extract()?;
                let ok = match k.as_str() {
                    "range_style" => ["plain", "ile"].contains(&s.as_str()),
                    "letters" => ["speech", "tdk"].contains(&s.as_str()),
                    _ => ["short", "full"].contains(&s.as_str()),
                };
                if !ok {
                    return Err(PyValueError::new_err(format!("invalid value for {k}: {s:?}")));
                }
                match k.as_str() {
                    "range_style" => o.range_style = Some(s),
                    "letters" => o.letters = Some(s),
                    _ => o.currency_style = Some(s),
                }
            }
            _ => return Err(PyValueError::new_err(format!("unknown option {k:?}"))),
        }
    }
    Ok(o)
}

/// Turkish text normalizer backed by an embedded Prolog machine.
#[pyclass(unsendable, module = "tr_tn_prolog")]
struct Normalizer(Backend);

/// Scryer always; SWI-Prolog when the wheel was built with `--features python,swi`.
enum Backend {
    Scryer(crate::Normalizer),
    #[cfg(feature = "swi")]
    Swi(crate::SwiNormalizer),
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

fn engine_name(engine: &str) -> PyResult<&'static str> {
    match engine {
        "scryer" => Ok("scryer"),
        #[cfg(feature = "swi")]
        "swi" => Ok("swi"),
        _ => Err(PyValueError::new_err(format!(
            "unknown or unavailable engine {engine:?} (this build has: {})",
            if cfg!(feature = "swi") { "scryer, swi" } else { "scryer" }
        ))),
    }
}

#[pymethods]
impl Normalizer {
    /// Normalizer(engine="scryer"); engine="swi" needs a build with SWI-Prolog.
    #[new]
    #[pyo3(signature = (engine = "scryer"))]
    fn new(engine: &str) -> PyResult<Self> {
        Ok(Normalizer(match engine_name(engine)? {
            #[cfg(feature = "swi")]
            "swi" => Backend::Swi(crate::SwiNormalizer::new()),
            _ => Backend::Scryer(crate::Normalizer::new()),
        }))
    }

    /// normalize(text, **options) -> str. Options: range_style ("plain" | "ile"),
    /// letters ("speech" | "tdk"), currency_style ("short" | "full"),
    /// spell_acronyms (bool), expand_abbreviations (bool).
    #[pyo3(signature = (text, **options))]
    fn normalize(&mut self, text: &str, options: Option<&Bound<'_, PyDict>>) -> PyResult<String> {
        let o = self::options(options)?;
        Ok(with_tn!(&mut self.0, tn => tn.normalize_with(text, &o)))
    }

    /// denormalize(text, currency_symbols=False) -> str: spoken words back to
    /// written form, checked by reading the result back.
    #[pyo3(signature = (text, currency_symbols = false))]
    fn denormalize(&mut self, text: &str, currency_symbols: bool) -> String {
        let o = ItnOptions { currency_symbols, ..ItnOptions::default() };
        with_tn!(&mut self.0, tn => tn.denormalize_with(text, &o))
    }

    /// denormalize_asr(text, drop_fillers=False, punctuate=False,
    /// asr_vocabulary=None, currency_symbols=False) -> str: ITN for speech
    /// recognizer output (colloquial times and numbers, digit runs, repairs).
    #[pyo3(signature = (text, drop_fillers = false, punctuate = false, asr_vocabulary = None, currency_symbols = false))]
    fn denormalize_asr(
        &mut self,
        text: &str,
        drop_fillers: bool,
        punctuate: bool,
        asr_vocabulary: Option<Vec<String>>,
        currency_symbols: bool,
    ) -> String {
        let o = ItnOptions { drop_fillers, punctuate, currency_symbols, asr_vocabulary: asr_vocabulary.unwrap_or_default() };
        with_tn!(&mut self.0, tn => tn.denormalize_asr_with_options(text, &o))
    }

    /// flag_uncertain(text) -> list[dict]: the judgement calls normalization
    /// makes (start, stop, text, reason, category, severity; byte offsets).
    fn flag_uncertain<'py>(&mut self, py: Python<'py>, text: &str) -> PyResult<Bound<'py, PyList>> {
        let spans = with_tn!(&mut self.0, tn => tn.flag_uncertain(text));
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

    /// tokenize(text) -> list[(start, stop, text)] with byte offsets.
    fn tokenize(&mut self, text: &str) -> Vec<(usize, usize, String)> {
        with_tn!(&mut self.0, tn => tn.tokenize(text)).into_iter().map(|s| (s.start, s.stop, s.text)).collect()
    }

    /// split_sentences(text) -> list[(start, stop, text)] with byte offsets.
    fn split_sentences(&mut self, text: &str) -> Vec<(usize, usize, String)> {
        with_tn!(&mut self.0, tn => tn.split_sentences(text)).into_iter().map(|s| (s.start, s.stop, s.text)).collect()
    }
}

/// A pool of worker threads, each with its own normalizer, for batches.
/// Pool(threads=None) uses one thread per CPU. The GIL is released while a
/// batch runs.
#[pyclass(module = "tr_tn_prolog")]
struct Pool(PoolBackend);

enum PoolBackend {
    Scryer(crate::NormalizerPool),
    #[cfg(feature = "swi")]
    Swi(crate::SwiPool),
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

#[pymethods]
impl Pool {
    /// Pool(threads=None, engine="scryer"): threads=None is one per CPU.
    #[new]
    #[pyo3(signature = (threads = None, engine = "scryer"))]
    fn new(threads: Option<usize>, engine: &str) -> PyResult<Self> {
        let n = threads.unwrap_or_else(|| std::thread::available_parallelism().map(|n| n.get()).unwrap_or(1));
        Ok(Pool(match engine_name(engine)? {
            #[cfg(feature = "swi")]
            "swi" => PoolBackend::Swi(crate::SwiPool::new(n)),
            _ => PoolBackend::Scryer(crate::NormalizerPool::new(n)),
        }))
    }

    #[getter]
    fn threads(&self) -> usize {
        with_pool!(&self.0, p => p.threads())
    }

    /// normalize_batch(texts, **options) -> list[str]
    #[pyo3(signature = (texts, **options))]
    fn normalize_batch(&self, py: Python<'_>, texts: Vec<String>, options: Option<&Bound<'_, PyDict>>) -> PyResult<Vec<String>> {
        let o = self::options(options)?;
        Ok(py.allow_threads(|| with_pool!(&self.0, p => p.normalize_batch(&texts, &o))))
    }

    /// denormalize_batch(texts, currency_symbols=False) -> list[str]
    #[pyo3(signature = (texts, currency_symbols = false))]
    fn denormalize_batch(&self, py: Python<'_>, texts: Vec<String>, currency_symbols: bool) -> Vec<String> {
        let o = ItnOptions { currency_symbols, ..ItnOptions::default() };
        py.allow_threads(|| with_pool!(&self.0, pl => pl.denormalize_batch_with(&texts, &o, false)))
    }

    /// denormalize_asr_batch(texts, drop_fillers=False, punctuate=False,
    /// asr_vocabulary=None, currency_symbols=False) -> list[str]
    #[pyo3(signature = (texts, drop_fillers = false, punctuate = false, asr_vocabulary = None, currency_symbols = false))]
    fn denormalize_asr_batch(
        &self,
        py: Python<'_>,
        texts: Vec<String>,
        drop_fillers: bool,
        punctuate: bool,
        asr_vocabulary: Option<Vec<String>>,
        currency_symbols: bool,
    ) -> Vec<String> {
        let o = ItnOptions { drop_fillers, punctuate, currency_symbols, asr_vocabulary: asr_vocabulary.unwrap_or_default() };
        py.allow_threads(|| with_pool!(&self.0, pl => pl.denormalize_batch_with(&texts, &o, true)))
    }
}

#[pymodule]
fn tr_tn_prolog(m: &Bound<'_, PyModule>) -> PyResult<()> {
    m.add_class::<Normalizer>()?;
    m.add_class::<Pool>()?;
    Ok(())
}
