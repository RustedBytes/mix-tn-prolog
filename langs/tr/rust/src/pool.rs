//! Parallel batches: a pool of worker threads, each with its own Prolog
//! machine (a [`crate::Normalizer`] is not `Send`, so each lives on its thread).
//! Loading a machine costs about 0.5 s and the first sentences compile the
//! regexes they use, so keep a pool and reuse it.
//!
//! ```no_run
//! use tr_tn_prolog::{NormalizerPool, Options};
//! let pool = NormalizerPool::new(4);
//! let out = pool.normalize_batch(&["5 kg".to_string(), "14:30".to_string()], &Options::default());
//! ```

use crate::{Engine, ItnOptions, Options, ScryerEngine, Tn};
use std::marker::PhantomData;
use std::sync::mpsc::{channel, Receiver, Sender};
use std::sync::{Arc, Mutex};
use std::thread::JoinHandle;

enum Task {
    Normalize(String, Arc<Options>),
    Denormalize(String),
    DenormalizeAsr(String, bool),
    DenormalizeWith(String, Arc<ItnOptions>, bool),
}

struct Job {
    index: usize,
    task: Task,
    reply: Sender<(usize, String)>,
}

/// A fixed set of worker threads with one normalizer (one Prolog engine)
/// each.
pub struct Pool<E: Engine> {
    jobs: Mutex<Option<Sender<Job>>>,
    workers: Vec<JoinHandle<()>>,
    engine: PhantomData<fn() -> E>,
}

/// A pool of Scryer normalizers.
pub type NormalizerPool = Pool<ScryerEngine>;

impl<E: Engine + 'static> Pool<E> {
    /// Starts `threads` workers (at least one). Each loads its machine in the
    /// background; the first batch waits for them.
    pub fn new(threads: usize) -> Self {
        let (tx, rx) = channel::<Job>();
        let rx = Arc::new(Mutex::new(rx));
        let workers = (0..threads.max(1))
            .map(|_| {
                let rx: Arc<Mutex<Receiver<Job>>> = Arc::clone(&rx);
                std::thread::spawn(move || {
                    let mut tn = Tn::<E>::new();
                    loop {
                        let job = { rx.lock().unwrap().recv() };
                        let Ok(job) = job else { break };
                        let out = match job.task {
                            Task::Normalize(text, opts) => tn.normalize_with(&text, &opts),
                            Task::Denormalize(text) => tn.denormalize(&text),
                            Task::DenormalizeAsr(text, drop) => tn.denormalize_asr_with(&text, drop),
                            Task::DenormalizeWith(text, o, true) => tn.denormalize_asr_with_options(&text, &o),
                            Task::DenormalizeWith(text, o, false) => tn.denormalize_with(&text, &o),
                        };
                        let _ = job.reply.send((job.index, out));
                    }
                })
            })
            .collect();
        Self { jobs: Mutex::new(Some(tx)), workers, engine: PhantomData }
    }

    /// A pool with one worker per available CPU.
    pub fn with_available_parallelism() -> Self {
        Self::new(std::thread::available_parallelism().map(|n| n.get()).unwrap_or(1))
    }

    /// Number of worker threads.
    pub fn threads(&self) -> usize {
        self.workers.len()
    }

    fn run(&self, tasks: impl Iterator<Item = Task>) -> Vec<String> {
        let (reply, results) = channel();
        let mut n = 0;
        {
            let guard = self.jobs.lock().unwrap();
            let jobs = guard.as_ref().expect("pool is running");
            for (index, task) in tasks.enumerate() {
                jobs.send(Job { index, task, reply: reply.clone() }).expect("workers are alive");
                n += 1;
            }
        }
        drop(reply);
        let mut out = vec![String::new(); n];
        for (i, s) in results.iter().take(n) {
            out[i] = s;
        }
        out
    }

    /// Text -> spoken words for every text, in order.
    pub fn normalize_batch<S: AsRef<str>>(&self, texts: &[S], options: &Options) -> Vec<String> {
        let opts = Arc::new(options.clone());
        self.run(texts.iter().map(|t| Task::Normalize(t.as_ref().to_owned(), Arc::clone(&opts))))
    }

    /// Spoken words -> text for every text, in order.
    pub fn denormalize_batch<S: AsRef<str>>(&self, texts: &[S]) -> Vec<String> {
        self.run(texts.iter().map(|t| Task::Denormalize(t.as_ref().to_owned())))
    }

    /// ASR inverse normalization ([`Tn::denormalize_asr_with`]) for every text.
    pub fn denormalize_asr_batch<S: AsRef<str>>(&self, texts: &[S], drop_fillers: bool) -> Vec<String> {
        self.run(texts.iter().map(|t| Task::DenormalizeAsr(t.as_ref().to_owned(), drop_fillers)))
    }
}

impl<E: Engine + 'static> Pool<E> {
    /// Inverse normalization with options, for every text (`asr` selects the ASR mode).
    pub fn denormalize_batch_with<S: AsRef<str>>(&self, texts: &[S], options: &ItnOptions, asr: bool) -> Vec<String> {
        let o = Arc::new(options.clone());
        self.run(texts.iter().map(|t| Task::DenormalizeWith(t.as_ref().to_owned(), Arc::clone(&o), asr)))
    }
}

impl<E: Engine> Drop for Pool<E> {
    fn drop(&mut self) {
        self.jobs.lock().unwrap().take();
        for w in self.workers.drain(..) {
            let _ = w.join();
        }
    }
}
