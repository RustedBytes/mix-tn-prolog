//! Parallel batches: worker threads, each with its own backend (a [`crate::Tn`]
//! is not `Send`, so each lives on its thread).
//!
//! ```no_run
//! use mix_tn_prolog::{MixPool, MixOptions};
//! let pool = MixPool::new(4);
//! let out = pool.normalize_batch(&["5 kg", "o 15:00"], &MixOptions::default());
//! ```

use crate::{Backend, ItnOptions, MixOptions, ScryerBackend, Tn};
use std::marker::PhantomData;
use std::sync::mpsc::{channel, Receiver, Sender};
use std::sync::{Arc, Mutex};
use std::thread::JoinHandle;

enum Task {
    Normalize(String, Arc<MixOptions>),
    Denormalize(String, Arc<MixOptions>, Option<Arc<ItnOptions>>),
}

struct Job {
    index: usize,
    task: Task,
    reply: Sender<(usize, String)>,
}

/// A fixed set of worker threads with one normalizer each.
pub struct Pool<B: Backend> {
    jobs: Mutex<Option<Sender<Job>>>,
    workers: Vec<JoinHandle<()>>,
    backend: PhantomData<fn() -> B>,
}

/// A pool of Scryer normalizers.
pub type MixPool = Pool<ScryerBackend>;

impl<B: Backend + 'static> Pool<B> {
    /// Starts `threads` workers (at least one).
    pub fn new(threads: usize) -> Self {
        let (tx, rx) = channel::<Job>();
        let rx = Arc::new(Mutex::new(rx));
        let workers = (0..threads.max(1))
            .map(|_| {
                let rx: Arc<Mutex<Receiver<Job>>> = Arc::clone(&rx);
                std::thread::spawn(move || {
                    let mut tn = Tn::<B>::new();
                    loop {
                        let job = { rx.lock().unwrap().recv() };
                        let Ok(job) = job else { break };
                        let out = match job.task {
                            Task::Normalize(text, o) => tn.normalize_with(&text, &o),
                            Task::Denormalize(text, o, None) => tn.denormalize_with(&text, &o),
                            Task::Denormalize(text, o, Some(i)) => tn.denormalize_asr_with(&text, &o, &i),
                        };
                        let _ = job.reply.send((job.index, out));
                    }
                })
            })
            .collect();
        Self { jobs: Mutex::new(Some(tx)), workers, backend: PhantomData }
    }

    /// A pool with one worker per available CPU.
    pub fn with_available_parallelism() -> Self {
        Self::new(std::thread::available_parallelism().map(|n| n.get()).unwrap_or(1))
    }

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
    pub fn normalize_batch<S: AsRef<str>>(&self, texts: &[S], options: &MixOptions) -> Vec<String> {
        let o = Arc::new(options.clone());
        self.run(texts.iter().map(|t| Task::Normalize(t.as_ref().to_owned(), Arc::clone(&o))))
    }

    /// Spoken words -> text for every text, in order.
    pub fn denormalize_batch<S: AsRef<str>>(&self, texts: &[S], options: &MixOptions) -> Vec<String> {
        let o = Arc::new(options.clone());
        self.run(texts.iter().map(|t| Task::Denormalize(t.as_ref().to_owned(), Arc::clone(&o), None)))
    }

    /// ASR inverse normalization for every text, in order.
    pub fn denormalize_asr_batch<S: AsRef<str>>(&self, texts: &[S], options: &MixOptions, itn: &ItnOptions) -> Vec<String> {
        let o = Arc::new(options.clone());
        let i = Arc::new(itn.clone());
        self.run(texts.iter().map(|t| Task::Denormalize(t.as_ref().to_owned(), Arc::clone(&o), Some(Arc::clone(&i)))))
    }
}

impl<B: Backend> Drop for Pool<B> {
    fn drop(&mut self) {
        self.jobs.lock().unwrap().take();
        for w in self.workers.drain(..) {
            let _ = w.join();
        }
    }
}
