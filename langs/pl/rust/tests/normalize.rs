// cargo test --release   (add --features swi to test the SWI engine too)
use pl_tn_prolog::{ItnOptions, Normalizer, NormalizerPool, Options};

#[test]
fn api() {
    let mut tn = Normalizer::new();
    assert_eq!(tn.normalize("Zostało do 5 km."), "Zostało do pięciu kilometrów.");
    assert_eq!(tn.normalize("W 2024 roku"), "W dwa tysiące dwudziestym czwartym roku");
    assert_eq!(tn.normalize("2 osoby"), "dwie osoby");
    let c = Options { range_style: Some("compact".into()), ..Options::default() };
    assert_eq!(tn.normalize_with("5-7 kg.", &c), "pięć-siedem kilogramów.");
    let v = Options { vocabulary: vec![("Huawei".into(), "hułej".into())], ..Options::default() };
    assert_eq!(tn.normalize_with("Huawei", &v), "hułej");
    assert_eq!(tn.denormalize("w dwa tysiące dwudziestym czwartym roku"), "w 2024 roku");
    assert_eq!(tn.denormalize("jeden z nich"), "jeden z nich");
    assert_eq!(tn.denormalize_asr("wpół do trzeciej"), "2:30");
    assert_eq!(tn.denormalize_asr_with("yyy dwa i pół tysiąca złotych", true), "2500 zł");
    let o = ItnOptions { punctuate: true, ..ItnOptions::default() };
    assert_eq!(tn.denormalize_asr_with_options("ile to kosztuje", &o), "Ile to kosztuje?");
    let f = tn.flag_uncertain("w 5 km");
    assert_eq!(f[0].category, "case_by_preposition");
    let toks: Vec<String> = tn.tokenize("Cena 5 zł.").into_iter().map(|s| s.text).collect();
    assert_eq!(toks, ["Cena", "5", "zł", "."]);
    assert_eq!(tn.split_sentences("Np. tak. Dobrze?").len(), 2);
}

#[test]
fn pool() {
    let pool = NormalizerPool::new(2);
    let texts = ["do 5 km", "w 2024 roku", "o 14:30", "w XXI wieku"];
    let spoken = pool.normalize_batch(&texts, &Options::default());
    assert_eq!(spoken, ["do pięciu kilometrów", "w dwa tysiące dwudziestym czwartym roku", "o czternastej trzydzieści", "w dwudziestym pierwszym wieku"]);
    assert_eq!(pool.denormalize_batch(&spoken), ["do 5 km", "w 2024 roku", "o 14:30", "w XXI wieku"]);
}

#[cfg(feature = "swi")]
#[test]
fn swi_matches_scryer() {
    let mut s = Normalizer::new();
    let mut w = pl_tn_prolog::SwiNormalizer::new();
    for t in ["Od 1 do 15 maja jest święto.", "Dzwoń: +48 123 456 789.", "Na 3. piętrze w latach 90."] {
        assert_eq!(s.normalize(t), w.normalize(t));
        let sp = s.normalize(t);
        assert_eq!(s.denormalize(&sp), w.denormalize(&sp));
    }
}
