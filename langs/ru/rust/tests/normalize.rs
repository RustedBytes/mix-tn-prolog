//! API tests (the gold sets and the round trip live in ../tests).
use ru_tn_prolog::{ItnOptions, Normalizer, NormalizerPool, Options};

#[test]
fn api() {
    let mut tn = Normalizer::new();
    assert_eq!(tn.normalize("Расстояние до 5 км."), "Расстояние до пяти километров.");
    assert_eq!(tn.normalize("В 2024 году"), "В две тысячи двадцать четвёртом году");
    assert_eq!(tn.normalize("1 неделя"), "одна неделя");
    let ft = Options { range_style: Some("from_to".into()), ..Options::default() };
    assert_eq!(tn.normalize_with("5-7 кг.", &ft), "от пяти до семи килограммов.");
    let v = Options { vocabulary: vec![("Huawei".into(), "хуавей".into())], ..Options::default() };
    assert_eq!(tn.normalize_with("Huawei", &v), "хуавей");
    assert_eq!(tn.denormalize("в две тысячи двадцать четвёртом году"), "в 2024 году");
    assert_eq!(tn.denormalize("он один"), "он один");
    assert_eq!(tn.denormalize_asr("в половине третьего"), "в 2:30");
    assert_eq!(tn.denormalize_asr_with("ээ полторы тысячи рублей", true), "1500 руб.");
    let o = ItnOptions { punctuate: true, ..ItnOptions::default() };
    assert_eq!(tn.denormalize_asr_with_options("сколько стоит", &o), "Сколько стоит?");
    let f = tn.flag_uncertain("в 5 км");
    assert_eq!((f[0].start, f[0].stop, f[0].category.as_str()), (3, 4, "case_by_preposition"));
    let toks: Vec<String> = tn.tokenize("Цена 5 руб.").into_iter().map(|s| s.text).collect();
    assert_eq!(toks, ["Цена", "5", "руб", "."]);
    assert_eq!(tn.split_sentences("Т.е. так. Да?").len(), 2);
}

#[test]
fn pool_keeps_order() {
    let pool = NormalizerPool::new(2);
    let texts = ["до 5 км", "в 2024 году", "в 14:30", "21-й век"];
    let spoken = pool.normalize_batch(&texts, &Options::default());
    assert_eq!(spoken, ["до пяти километров", "в две тысячи двадцать четвёртом году", "в четырнадцать тридцать", "двадцать первый век"]);
    assert_eq!(pool.denormalize_batch(&spoken), ["до 5 км", "в 2024 году", "в 14:30", "XXI век"]);
}

#[cfg(feature = "swi")]
#[test]
fn swi_engine_matches_scryer() {
    let mut s = Normalizer::new();
    let mut w = ru_tn_prolog::SwiNormalizer::new();
    for t in ["С 1 по 15 мая будет праздник.", "Звоните +7 (495) 123-45-67.", "На 5-м этаже в 1990-х годах."] {
        assert_eq!(s.normalize(t), w.normalize(t));
        let sp = s.normalize(t);
        assert_eq!(s.denormalize(&sp), w.denormalize(&sp));
        assert_eq!(s.flag_uncertain(t), w.flag_uncertain(t));
    }
}
