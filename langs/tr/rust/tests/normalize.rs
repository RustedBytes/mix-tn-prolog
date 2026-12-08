//! API tests (the gold sets and the round trip live in ../tests).
use tr_tn_prolog::{ItnOptions, Normalizer, NormalizerPool, Options};

#[test]
fn api() {
    let mut tn = Normalizer::new();
    assert_eq!(tn.normalize("2024'te 5 kg aldım."), "iki bin yirmi dörtte beş kilogram aldım.");
    assert_eq!(tn.normalize("Fiyatı 12,50 TL'ye düştü."), "Fiyatı on iki lira elli kuruşa düştü.");
    assert_eq!(tn.normalize("TBMM'de"), "te be me mede");
    let ile = Options { range_style: Some("ile".into()), ..Options::default() };
    assert_eq!(tn.normalize_with("5-6 kişi", &ile), "beş ile altı kişi");
    assert_eq!(tn.denormalize("saat on dört otuzda"), "saat 14:30'da");
    assert_eq!(tn.denormalize("o yedi"), "o yedi");
    assert_eq!(tn.denormalize_asr("dokuzu çeyrek geçe"), "9:15'te");
    assert_eq!(tn.denormalize_asr_with("ııı iki buçuk milyon lira", true), "2,5 milyon TL");
    let toks: Vec<String> = tn.tokenize("Ankara'da 5 kg.").into_iter().map(|s| s.text).collect();
    assert_eq!(toks, ["Ankara'da", "5", "kg", "."]);
    let o = ItnOptions { punctuate: true, asr_vocabulary: vec!["Üsküdar".into()], ..ItnOptions::default() };
    assert_eq!(tn.denormalize_asr_with_options("uskudar saat kaçta", &o), "Üsküdar saat kaçta?");
    let sym = ItnOptions { currency_symbols: true, ..ItnOptions::default() };
    assert_eq!(tn.denormalize_with("yüz dolar", &sym), "$100");
    let v = Options { vocabulary: vec![("Huawei".into(), "vavey".into())], ..Options::default() };
    assert_eq!(tn.normalize_with("Huawei'den", &v), "vaveyden");
    let f = tn.flag_uncertain("Sayfa 5. Sonra");
    assert_eq!((f[0].start, f[0].stop, f[0].category.as_str()), (6, 8, "ordinal_or_sentence_end"));
    let sents = tn.split_sentences("Dr. Ali geldi. Nasılsın?");
    assert_eq!(sents.len(), 2);
    assert_eq!((sents[1].start, sents[1].stop), (15, 26));
}

#[test]
fn pool_keeps_order() {
    let pool = NormalizerPool::new(2);
    let texts = ["5 kg", "%50'ye", "saat 14:30", "21. yüzyıl"];
    let spoken = pool.normalize_batch(&texts, &Options::default());
    assert_eq!(spoken, ["beş kilogram", "yüzde elliye", "saat on dört otuz", "yirmi birinci yüzyıl"]);
    assert_eq!(pool.denormalize_batch(&spoken), texts);
    assert_eq!(pool.denormalize_asr_batch(&["iki buçuk kilometre"], false), ["2,5 km"]);
}

#[cfg(feature = "swi")]
#[test]
fn swi_engine_matches_scryer() {
    let mut s = Normalizer::new();
    let mut w = tr_tn_prolog::SwiNormalizer::new();
    for t in ["Enflasyon %64,77 oldu.", "Numaram 0532 123 45 67.", "II. Dünya Savaşı 1939-1945"] {
        assert_eq!(s.normalize(t), w.normalize(t));
        let sp = s.normalize(t);
        assert_eq!(s.denormalize(&sp), w.denormalize(&sp));
        assert_eq!(s.flag_uncertain(t), w.flag_uncertain(t));
    }
}
