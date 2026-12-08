//! API tests (the gold sets and the round trip live in ../tests).
use en_tn_prolog::{ItnOptions, Normalizer, NormalizerPool, Options};

#[test]
fn api() {
    let mut tn = Normalizer::new();
    assert_eq!(tn.normalize("I paid $1.50 in 1990."), "I paid one dollar and fifty cents in nineteen ninety.");
    assert_eq!(tn.normalize("Henry VIII"), "Henry the eighth");
    let uk = Options { and_style: Some("uk".into()), ..Options::default() };
    assert_eq!(tn.normalize_with("105", &uk), "one hundred and five");
    let v = Options { vocabulary: vec![("Huawei".into(), "wah way".into())], ..Options::default() };
    assert_eq!(tn.normalize_with("Huawei", &v), "wah way");
    assert_eq!(tn.denormalize("on march fifteenth twenty twenty four"), "on March 15, 2024");
    assert_eq!(tn.denormalize("one of them"), "one of them");
    assert_eq!(tn.denormalize_asr("quarter to five"), "4:45");
    assert_eq!(tn.denormalize_asr_with("um a hundred dollars", true), "$100");
    let o = ItnOptions { punctuate: true, ..ItnOptions::default() };
    assert_eq!(tn.denormalize_asr_with_options("what time is it", &o), "What time is it?");
    let f = tn.flag_uncertain("Due 03/04/2024");
    assert_eq!((f[0].start, f[0].stop, f[0].category.as_str()), (4, 14, "date_order"));
    let toks: Vec<String> = tn.tokenize("It's $5.").into_iter().map(|s| s.text).collect();
    assert_eq!(toks, ["It's", "$", "5", "."]);
    assert_eq!(tn.split_sentences("Dr. Smith came. He left!").len(), 2);
}

#[test]
fn pool_keeps_order() {
    let pool = NormalizerPool::new(2);
    let texts = ["$25", "50%", "5 km", "21st"];
    let spoken = pool.normalize_batch(&texts, &Options::default());
    assert_eq!(spoken, ["twenty five dollars", "fifty percent", "five kilometers", "twenty first"]);
    assert_eq!(pool.denormalize_batch(&spoken), texts);
}

#[cfg(feature = "swi")]
#[test]
fn swi_engine_matches_scryer() {
    let mut s = Normalizer::new();
    let mut w = en_tn_prolog::SwiNormalizer::new();
    for t in ["She was born on March 15, 2024.", "Call (555) 123-4567 now.", "World War II ended in 1945."] {
        assert_eq!(s.normalize(t), w.normalize(t));
        let sp = s.normalize(t);
        assert_eq!(s.denormalize(&sp), w.denormalize(&sp));
        assert_eq!(s.flag_uncertain(t), w.flag_uncertain(t));
    }
}
