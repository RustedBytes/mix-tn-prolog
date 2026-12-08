// cargo test --release   (add --features swi to compare with the SWI backend)
use mix_tn_prolog::{ItnOptions, Lang, Mix, MixOptions, MixPool};

#[test]
fn api() {
    let mut tn = Mix::new();
    assert_eq!(tn.normalize("Mam spotkanie o 15:00, потом поеду домой."), "Mam spotkanie o piętnastej, потом поеду домой.");
    assert_eq!(tn.normalize("I paid 100 złotych za bilet."), "I paid sto złotych za bilet.");
    let mut o = MixOptions::languages(&[Lang::Ru]);
    o.language_options.insert(Lang::Ru, vec![("range_style".into(), "from_to".into())]);
    assert_eq!(tn.normalize_with("5-7 кг.", &o), "от пяти до семи килограммов.");
    assert_eq!(tn.denormalize("mam spotkanie o piętnastej потом поеду домой"), "mam spotkanie o 15:00 потом поеду домой");
    let i = ItnOptions { drop_fillers: true, punctuate: true, ..ItnOptions::default() };
    assert_eq!(
        tn.denormalize_asr_with("um can you call me at half past three а потом в семь вечера", &MixOptions::default(), &i),
        "Can you call me at 3:30 а потом в 7 вечера?"
    );
    let segs = tn.segments("Привіт, how are you?");
    assert_eq!(segs.iter().map(|s| s.language).collect::<Vec<_>>(), [Lang::Uk, Lang::En]);
    assert_eq!(segs[0].text, "Привіт,");
    let f = tn.flag_uncertain("Это 05.06.2024.");
    assert_eq!((f[0].start, f[0].stop, f[0].category.as_str()), (7, 17, "date_order"));
    assert_eq!(tn.split_sentences("Привіт. Hello! Cześć?").len(), 3);
    let host = MixOptions { foreign_words: Some("host".into()), ..MixOptions::default() };
    assert_eq!(tn.segments_with("Купил iPhone вчера.", &host).len(), 1);
}

#[test]
fn pool() {
    let pool = MixPool::new(2);
    let texts = ["Привіт, how are you?", "Toplantı saat 10'da, then lunch."];
    let spoken = pool.normalize_batch(&texts, &MixOptions::default());
    assert_eq!(spoken, ["Привіт, how are you?", "Toplantı saat onda, then lunch."]);
    assert_eq!(pool.denormalize_batch(&spoken, &MixOptions::default()), ["Привіт, how are you?", "Toplantı saat 10'da, then lunch."]);
}

#[cfg(feature = "swi")]
#[test]
fn swi_matches_scryer() {
    let mut s = Mix::new();
    let mut w = mix_tn_prolog::SwiMix::new();
    for t in ["Встреча в 14:30, then at 7 pm.", "Ціна 250 грн, а в Польщі це 30 zł.", "W XXI wieku, in the 21st century, в XXI веке."] {
        assert_eq!(s.normalize(t), w.normalize(t));
        let sp = s.normalize(t);
        assert_eq!(s.denormalize(&sp), w.denormalize(&sp));
        assert_eq!(s.segments(t), w.segments(t));
    }
}
