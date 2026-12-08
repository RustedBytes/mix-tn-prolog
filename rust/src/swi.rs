//! SWI-Prolog backend (feature `swi`): one embedded SWI-Prolog with the router
//! and all five languages (`mixtn.pl`), about 3× faster than Scryer for ITN.
//!
//! The sources and lexicons are compiled into the binary and written to a
//! private directory on first use (`$MIX_TN_PROLOG_DIR`, or the system temp
//! directory), then loaded once per process. Every thread gets its own
//! Prolog engine; the loaded program is shared.
//!
//! ```no_run
//! use mix_tn_prolog::SwiMix;
//! let mut tn = SwiMix::new();
//! assert_eq!(tn.normalize("5 kg"), "five kilograms");
//! ```

use crate::{decode_pieces, string, Backend, ItnOptions, MixOptions, Piece, Pool, Substring, Tn, UncertainSpan};
use std::ffi::{c_char, c_int, c_void, CString};
use std::marker::PhantomData;
use std::path::PathBuf;
use std::sync::OnceLock;

include!(concat!(env!("OUT_DIR"), "/files.rs"));

/// The normalizer on embedded SWI-Prolog.
pub type SwiMix = Tn<SwiBackend>;
/// A pool of SWI normalizers: one Prolog engine per worker, one shared database.
pub type SwiMixPool = Pool<SwiBackend>;

type TermT = usize;
type FidT = usize;
type PredicateT = *mut c_void;
type ModuleT = *mut c_void;

const PL_ATOM: c_int = 2;
const PL_STRING: c_int = 6;
const REP_UTF8: u32 = 0x0010_0000;
const CVT_STRING: u32 = 0x0000_0002;
const CVT_LIST: u32 = 0x0000_0004;
const BUF_STACK: u32 = 0x0001_0000;
const PL_Q_NODEBUG: c_int = 0x0004;
const PL_Q_CATCH_EXCEPTION: c_int = 0x0008;

#[link(name = "swipl")]
extern "C" {
    fn PL_initialise(argc: c_int, argv: *mut *mut c_char) -> c_int;
    fn PL_is_initialised(argc: *mut c_int, argv: *mut *mut *mut c_char) -> c_int;
    fn PL_thread_self() -> c_int;
    fn PL_thread_attach_engine(attr: *mut c_void) -> c_int;
    fn PL_thread_destroy_engine() -> c_int;
    fn PL_open_foreign_frame() -> FidT;
    fn PL_discard_foreign_frame(fid: FidT);
    fn PL_new_term_refs(n: c_int) -> TermT;
    fn PL_put_chars(t: TermT, flags: c_int, len: usize, s: *const c_char) -> c_int;
    fn PL_get_nchars(t: TermT, len: *mut usize, s: *mut *mut c_char, flags: u32) -> c_int;
    fn PL_predicate(name: *const c_char, arity: c_int, module: *const c_char) -> PredicateT;
    fn PL_call_predicate(m: ModuleT, flags: c_int, pred: PredicateT, t0: TermT) -> c_int;
}

/// The Prolog side of the bridge: goal texts in, `Out` as text out (spans and
/// substrings as fields separated by U+001F, records by U+001E).
const BRIDGE: &str = r#":- module(mx_bridge, [mx_text/2, mx_spans/2, mx_subs/2]).
:- encoding(utf8).
:- use_module(mixtn).
:- use_module(mix_lang).
:- set_prolog_flag(double_quotes, chars).

mx_out(Text, Out) :-
    term_string(G, Text, [variable_names(Vs), module(mx_bridge)]),
    memberchk('Out'=Out, Vs),
    catch(once(G), _, fail).

mx_text(Text, S) :- mx_out(Text, Out), is_list(Out), string_chars(S, Out).

mx_spans(Text, S) :-
    ( mx_out(Text, Out) -> true ; Out = [] ),
    findall(R, ( member(span(A, B, T, Re, C, V), Out),
                 format(string(R), "~d\x1f\~d\x1f\~s\x1f\~s\x1f\~w\x1f\~w", [A, B, T, Re, C, V]) ), Rs),
    atomic_list_concat(Rs, '\x1e\', S0), atom_string(S0, S).

mx_subs(Text, S) :-
    ( mx_out(Text, Out) -> true ; Out = [] ),
    findall(R, ( member(sub(A, B, T), Out), format(string(R), "~d\x1f\~d\x1f\~s", [A, B, T]) ), Rs),
    atomic_list_concat(Rs, '\x1e\', S0), atom_string(S0, S).
"#;

/// The directory holding the program, written once per process.
fn program_dir() -> &'static PathBuf {
    static DIR: OnceLock<PathBuf> = OnceLock::new();
    DIR.get_or_init(|| {
        let base = std::env::var_os("MIX_TN_PROLOG_DIR")
            .map(PathBuf::from)
            .unwrap_or_else(|| std::env::temp_dir().join(format!("mix-tn-prolog-{}", env!("CARGO_PKG_VERSION"))));
        let dir = base.join(format!("p{}", std::process::id()));
        for (name, text) in FILES.iter().copied().chain([("mx_bridge.pl", BRIDGE)]) {
            let path = dir.join(name);
            std::fs::create_dir_all(path.parent().unwrap()).expect("create the program directory");
            std::fs::write(&path, text).expect("write the program files");
        }
        dir
    })
}

/// Initializes SWI-Prolog and loads the program, once per process.
fn init() {
    static INIT: OnceLock<()> = OnceLock::new();
    INIT.get_or_init(|| unsafe {
        let dir = program_dir();
        if PL_is_initialised(std::ptr::null_mut(), std::ptr::null_mut()) == 0 {
            let args: Vec<CString> = ["mix_tn_prolog", "-q", "--no-signals", "--no-packs"]
                .iter()
                .map(|a| CString::new(*a).unwrap())
                .collect();
            let mut argv: Vec<*mut c_char> = args.iter().map(|a| a.as_ptr() as *mut c_char).collect();
            argv.push(std::ptr::null_mut());
            assert!(PL_initialise(args.len() as c_int, argv.as_mut_ptr()) != 0, "SWI-Prolog did not start");
            std::mem::forget(args);
        }
        let bridge = dir.join("mx_bridge.pl");
        let goal = format!("set_prolog_flag(encoding, utf8), use_module({}), mixtn:warm_up", quoted_atom(&bridge.to_string_lossy()));
        assert!(call_goal(&goal), "mix-tn-prolog: the Prolog program did not load from {}", dir.display());
    });
}

fn quoted_atom(s: &str) -> String {
    format!("'{}'", s.replace('\\', "\\\\").replace('\'', "\\'"))
}

/// Calls a goal given as text (setup only), through `mx_call_text/1`.
unsafe fn call_goal(goal: &str) -> bool {
    ensure_helper();
    let fid = PL_open_foreign_frame();
    let t = PL_new_term_refs(1);
    let pred = PL_predicate(c"mx_call_text".as_ptr(), 1, c"user".as_ptr());
    let ok = put_text(t, goal)
        && PL_call_predicate(std::ptr::null_mut(), PL_Q_NODEBUG | PL_Q_CATCH_EXCEPTION, pred, t) != 0;
    PL_discard_foreign_frame(fid);
    ok
}

/// `mx_call_text(+Text)`: reads and calls a goal; defined through
/// `consult` of a tiny in-memory file the first time.
unsafe fn ensure_helper() {
    static HELPER: OnceLock<()> = OnceLock::new();
    HELPER.get_or_init(|| {
        let dir = program_dir();
        let path = dir.join("mx_helper.pl");
        std::fs::write(
            &path,
            ":- module(mx_helper, []).\nuser:mx_call_text(T) :- term_string(G, T), call(G).\n",
        )
        .expect("write the helper");
        // load_files/1 is in system: call it directly through PL_call_predicate.
        let fid = PL_open_foreign_frame();
        let t = PL_new_term_refs(1);
        let pred = PL_predicate(c"load_files".as_ptr(), 1, c"system".as_ptr());
        let p = CString::new(path.to_string_lossy().as_bytes()).unwrap();
        let ok = PL_put_chars(t, PL_ATOM | REP_UTF8 as c_int, p.as_bytes().len(), p.as_ptr()) != 0
            && PL_call_predicate(std::ptr::null_mut(), PL_Q_NODEBUG | PL_Q_CATCH_EXCEPTION, pred, t) != 0;
        assert!(ok, "mix-tn-prolog: could not load the SWI helper");
        PL_discard_foreign_frame(fid);
    });
}

unsafe fn put_text(t: TermT, s: &str) -> bool {
    PL_put_chars(t, PL_STRING | REP_UTF8 as c_int, s.len(), s.as_ptr() as *const c_char) != 0
}

unsafe fn get_text(t: TermT) -> Option<String> {
    let mut len = 0usize;
    let mut p: *mut c_char = std::ptr::null_mut();
    if PL_get_nchars(t, &mut len, &mut p, CVT_STRING | CVT_LIST | BUF_STACK | REP_UTF8) == 0 {
        return None;
    }
    let bytes = std::slice::from_raw_parts(p as *const u8, len);
    Some(String::from_utf8_lossy(bytes).into_owned())
}

/// The whole program on SWI-Prolog, with a Prolog engine for this thread.
pub struct SwiBackend {
    attached: bool,
    _not_send: PhantomData<*const ()>,
}

impl SwiBackend {
    fn bridge(&mut self, pred: &'static std::ffi::CStr, goal: &str) -> Option<String> {
        unsafe {
            let fid = PL_open_foreign_frame();
            let t = PL_new_term_refs(2);
            let p = PL_predicate(pred.as_ptr(), 2, c"mx_bridge".as_ptr());
            let out = if put_text(t, goal)
                && PL_call_predicate(std::ptr::null_mut(), PL_Q_NODEBUG | PL_Q_CATCH_EXCEPTION, p, t) != 0
            {
                get_text(t + 1)
            } else {
                None
            };
            PL_discard_foreign_frame(fid);
            out
        }
    }

    fn spans(&mut self, goal: &str) -> Vec<UncertainSpan> {
        let Some(s) = self.bridge(c"mx_spans", goal) else { return Vec::new() };
        records(&s)
            .filter_map(|f| {
                (f.len() == 6).then(|| UncertainSpan {
                    start: f[0].parse().unwrap_or(0),
                    stop: f[1].parse().unwrap_or(0),
                    text: f[2].to_owned(),
                    reason: f[3].to_owned(),
                    category: f[4].to_owned(),
                    severity: f[5].to_owned(),
                })
            })
            .collect()
    }

    fn subs(&mut self, goal: &str) -> Vec<Substring> {
        let Some(s) = self.bridge(c"mx_subs", goal) else { return Vec::new() };
        records(&s)
            .filter_map(|f| {
                (f.len() == 3).then(|| Substring {
                    start: f[0].parse().unwrap_or(0),
                    stop: f[1].parse().unwrap_or(0),
                    text: f[2].to_owned(),
                })
            })
            .collect()
    }
}

fn records(s: &str) -> impl Iterator<Item = Vec<&str>> {
    s.split('\u{1e}').filter(|r| !r.is_empty()).map(|r| r.split('\u{1f}').collect())
}

/// The ITN option list: the ASR items before the mix options.
fn itn_list(opts: &MixOptions, asr: Option<&ItnOptions>) -> String {
    let base = opts.to_prolog();
    let Some(o) = asr else { return base };
    let mut items = vec!["asr".to_string()];
    if o.drop_fillers {
        items.push("fillers(drop)".into());
    }
    if o.punctuate {
        items.push("punctuate(true)".into());
    }
    if let Some(v) = o.vocab_item() {
        items.push(v);
    }
    format!("[{},{}", items.join(","), &base[1..])
}

impl Backend for SwiBackend {
    fn load() -> Self {
        init();
        let attached = unsafe {
            if PL_thread_self() == -1 {
                assert!(PL_thread_attach_engine(std::ptr::null_mut()) >= 0, "could not attach a Prolog engine");
                true
            } else {
                false
            }
        };
        Self { attached, _not_send: PhantomData }
    }

    fn pieces(&mut self, opts: &MixOptions, text: &str) -> Vec<Piece> {
        let goal = format!("mx_segments_text({}, {}, Out)", opts.to_prolog(), string(text));
        self.bridge(c"mx_text", &goal).map(|s| decode_pieces(&s)).unwrap_or_default()
    }

    fn normalize(&mut self, opts: &MixOptions, text: &str) -> String {
        let goal = format!("mx_tn_chars({}, {}, Out)", opts.to_prolog(), string(text));
        self.bridge(c"mx_text", &goal).unwrap_or_else(|| text.to_owned())
    }

    fn denormalize(&mut self, opts: &MixOptions, text: &str, asr: Option<&ItnOptions>) -> String {
        let goal = format!("mx_itn_chars({}, {}, Out)", itn_list(opts, asr), string(text));
        self.bridge(c"mx_text", &goal).unwrap_or_else(|| text.to_owned())
    }

    fn flag_uncertain(&mut self, opts: &MixOptions, text: &str) -> Vec<UncertainSpan> {
        self.spans(&format!("mx_flag_chars({}, {}, Out)", opts.to_prolog(), string(text)))
    }

    fn tokenize(&mut self, text: &str) -> Vec<Substring> {
        self.subs(&format!("mx_tokenize_subs({}, Out)", string(text)))
    }

    fn split_sentences(&mut self, text: &str) -> Vec<Substring> {
        self.subs(&format!("mx_sentence_subs({}, Out)", string(text)))
    }
}

impl Drop for SwiBackend {
    fn drop(&mut self) {
        if self.attached {
            unsafe {
                PL_thread_destroy_engine();
            }
        }
    }
}
