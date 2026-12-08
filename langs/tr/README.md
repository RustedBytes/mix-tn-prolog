# tr-tn-prolog

Turkish text normalization in Prolog: written text to spoken words (TN, for
TTS), spoken words back to written text (ITN), an ITN mode for speech
recognizer output (ASR), a report of the judgement calls TN makes
(`flag_uncertain`), a tokenizer and a sentence splitter.

The same `.pl` files run on SWI-Prolog and, inside Rust, on Scryer Prolog
(pure Rust) or embedded SWI-Prolog. Python bindings come from the Rust crate.

```console
$ swipl trtn.pl
?- normalize("2024'te İstanbul'a taşındık, 12,50 TL'ye.", S).
S = "iki bin yirmi dörtte İstanbul'a taşındık, on iki lira elli kuruşa.".
?- denormalize("toplantı saat on dört otuzda", T).
T = "toplantı saat 14:30'da".
?- denormalize_asr("dokuza çeyrek kala geldi", T).
T = "8:45'te geldi".
```

```rust
let mut tn = tr_tn_prolog::Normalizer::new();          // Scryer; SwiNormalizer with --features swi
tn.normalize("Enflasyon %64,77 oldu.");                 // "Enflasyon yüzde altmış dört virgül yetmiş yedi oldu."
tn.denormalize("yirmi birinci yüzyıl");                  // "21. yüzyıl"
tn.denormalize_asr_with("ııı iki buçuk milyon lira", true); // "2,5 milyon TL"
let pool = tr_tn_prolog::NormalizerPool::new(4);        // batches on threads
```

```python
import tr_tn_prolog as tn
n = tn.Normalizer()                       # tn.Normalizer(engine="swi") with the SWI wheel
n.normalize("5-6 kişi", range_style="ile")      # 'beş ile altı kişi'
n.denormalize("numaram sıfır beş yüz otuz iki yüz yirmi üç kırk beş altmış yedi")  # 'numaram 0532 123 45 67'
n.denormalize_asr("saat üç buçukta", drop_fillers=True)  # 'saat 3:30'da'
tn.Pool(4).normalize_batch(texts)
```

## TN: written → spoken

| Written | Spoken |
|---|---|
| 2024'te, 4'e, 1990'larda, 3'lük | iki bin yirmi dörtte, dörde, bin dokuz yüz doksanlarda, üçlük |
| 1.250.000 · 3,5 · 3,14159 · 1.2.3 | bir milyon iki yüz elli bin · üç virgül beş · üç virgül bir dört bir beş dokuz · bir nokta iki nokta üç |
| %50'ye · %3,5 · ‰5 | yüzde elliye · yüzde üç virgül beş · binde beş |
| 12,50 TL'ye · $100'a · €3,5 milyon · 5 milyon TL | on iki lira elli kuruşa · yüz dolara · üç virgül beş milyon avro · beş milyon lira |
| 5 km'den · 120 m² · 100 km/sa · -5 °C · 2.5 kg | beş kilometreden · yüz yirmi metrekare · saatte yüz kilometre · eksi beş derece · iki virgül beş kilogram |
| 14:30'da · saat 14.30 · 09:05 | on dört otuzda · saat on dört otuz · dokuz sıfır beş |
| 15.03.2024 · 19 Mayıs 1919'da | on beş mart iki bin yirmi dört · on dokuz Mayıs bin dokuz yüz on dokuzda |
| 21. yüzyıl · 3'üncü · 1.'ye · XXI. yüzyıl · IV. Murat | yirmi birinci yüzyıl · üçüncü · birinciye · yirmi birinci yüzyıl · dördüncü Murat |
| 3/4'ü · 12/3 | dörtte üçü · on iki bölü üç |
| 5-6 kişi · 2023-2024 · 3:1 | beş altı kişi · iki bin yirmi üç iki bin yirmi dört · üç bir |
| 0532 123 45 67 · +90 … · (0212) 555 12 34 | sıfır beş yüz otuz iki yüz yirmi üç kırk beş altmış yedi · artı doksan … |
| TBMM'de · THY'nin · NATO'ya · COVID-19 · G20 · 4G | te be me mede · te ha yenin · Nato'ya · Kovid on dokuz · ge yirmi · dört ge |
| Dr. · Prof. · vb. · Cad. No. 15 · A.Ş. · M.Ö. | doktor · profesör · ve benzeri · caddesi numara on beş · anonim şirketi · milattan önce |
| 2 + 2 = 4 · 3 x 4 · info@ornek.com.tr | iki artı iki eşittir dört · üç çarpı dört · info et ornek nokta com nokta tr |
| https://www.ornek.com.tr/haber/123 | www nokta ornek nokta com nokta tr slaş haber slaş yüz yirmi üç |
| 2024-03-15 · 13.00'te · 09.10 | on beş mart iki bin yirmi dört · on üçte · dokuz on |
| 1½ kg · ½ bardak · 2¼ saat · 1/2 kg · 1/4 litre | bir buçuk kilogram · yarım bardak · iki tam dörtte bir saat · yarım kilogram · çeyrek litre |
| Boyu 1,80 m · 65+ · 100 °F | bir metre seksen · altmış beş artı · yüz derece Fahrenhayt |
| TR12 0006 4000 … (IBAN) · 4543 1234 5678 9012 | te re on iki sıfır sıfır sıfır altı … · dört beş dört üç … (digit by digit) |
| Google'da · WhatsApp'tan · iPhone · Instagram | gugılda · vatsaptan · ayfon · instagram |
| #gündem · Marka™ · © | heştek gündem · Marka · telif hakkı |
| Аnkara (Cyrillic А) | Ankara (look-alike letters inside Latin words are repaired) |

Suffixes follow the spoken word: a suffix written after digits is kept
("5'te" → "beşte", with "dört" softening to "dörd-"); one written after a
symbol or abbreviation is re-harmonized onto the spoken unit ("TL'ye" →
"liraya", "kg'a" → "kilograma", "100 °C'de" → "yüz derecede").

An "N." is an ordinal before a lowercase word or a known capitalized noun
("1. Dünya Savaşı", "3. Cadde", "III. Selim"); before another capital it is
a number that ends the sentence ("Sayfa 5. Sonra …"). "HH.MM" is a time
after "saat", before a suffix or a dash, or when the minutes are 00, 15, 30
or 45 or the hour has a leading zero ("13.00", "09.10"); "3.14" stays a number.

Lexicons: about 110 abbreviations (titles, addresses, days, months,
languages), 100 units, 35 currencies, 80 foreign words and brands, acronyms
read as words (NATO, TÜBİTAK, COVID, BIST, IBAN …).

Options (`normalize(Options, Text, Spoken)`, Rust `Options`, Python kwargs):

| Option | Values (default first) |
|---|---|
| `range_style` | `plain` "beş altı kişi" · `ile` "beş ile altı kişi" |
| `letters` | `speech` K, H = "ka", "ha" (PKK, THY) · `tdk` "ke", "he" |
| `currency_style` | `short` "lira" · `full` "Türk lirası" |
| `spell_acronyms` | `true` · `false` (leave "TBMM" as is) |
| `expand_abbreviations` | `true` · `false` |
| `foreign_words` | `true` ("Google" → "gugıl") · `false` |
| `vocabulary` | your readings, checked first: `[Word-Reading]`; Rust `Vec<(String, String)>`; Python `{"Huawei": "vavey"}` |

## ITN: spoken → written

Proposals are built for the next words, longest first, and one is taken only
if TN reads it back as the same words (case and apostrophes ignored; the
option variants above are accepted too). So the output is always something
the normalizer says the same way, and suffixes come out right ("dörtte üçü"
→ "3/4'ü", "on iki lira elli kuruşa" → "12,50 TL'ye").

Written style: digits (dots from 10.000 on: "12.500 TL"), "TL" for lira,
unit symbols ("5 km", "120 m²", "37,5°"), time units as words ("15 dakika"),
"saat 14:30'da", "15 Mart 2024", "Mart 2024'te", "%25", "%10-15",
"21. yüzyıl" (ordinals from 10, and smaller ones before kat, sınıf, madde,
cadde, lig …: "üçüncü kat" → "3. kat"; "ikinci el", "birinci oldu" stay),
"2 milyon", "-5", "444 0 444", "info@ornek.com.tr", "www.google.com.tr",
"1.2.3", acronyms from letter names ("te be me mede" → "TBMM'de") or words
("natoya" → "NATO'ya"). Dollars, euros and pounds stay words unless
`currency_symbols` is on ("yüz dolar" → "$100").

Number words that are also ordinary words stay words unless a counted noun,
unit or currency follows, or a context word ("saat", "sayfa", "sabah" …)
comes before: "o yedi" (ate), "masanın altı", "yüzünü yıkadı", "otobüse
bin", "onu gördüm", "bir gün", "üç kardeş" stay; "yedi kişi" → "7 kişi",
"sayfa beş" → "sayfa 5", "saat dokuzda" → "saat 9'da". "bir" alone is
always the article.

## ASR mode

`denormalize_asr` adds forms that TN never produces, taken as they are:

| Spoken | Written |
|---|---|
| saat üç buçukta · akşam yedi buçukta | saat 3:30'da · akşam 7:30'da |
| dokuzu çeyrek geçe · saat on biri yirmi geçiyor | 9:15'te · saat 11:20 |
| dokuza çeyrek kala · dokuza beş var | 8:45'te · 8:55 |
| iki buçuk milyon lira · bir buçuk saat · otuz yedi buçuk derece | 2,5 milyon TL · 1,5 saat · 37,5° |
| sıfır beş üç iki bir iki üç dört beş altı yedi (digit by digit) | 0532 123 45 67 |
| 3 buçukta · 2 bin lira · 5 kilometre (digits from the recognizer) | 3:30'da · 2000 TL · 5 km |
| on üç otuzda | 13:30'da |
| ııı, eee, hmm (with `fillers(drop)` / `drop_fillers=True`) | removed |
| bes kisi · dorde ceyrek var · uc bucukta (no Turkish letters) | 5 kişi · 3:45 · 3:30'da |
| uskudar, kadıkoy (with `asr_vocabulary` Üsküdar, Kadıköy) | Üsküdar, Kadıköy |
| geliyor musun · saat kaçta (with `punctuate`) | Geliyor musun? · Saat kaçta? |
| ayın on beşi | ayın 15'i |

Options: `fillers(drop)`, `punctuate(true)` (capital first letter; "?" after
a question particle "mı/mi/mu/mü…" or a question word, else "."),
`asr_vocabulary(Words)` (a word one edit away — two from 8 letters — or the
same without Turkish letters, from exactly one vocabulary word, becomes it),
`currency_symbols(true)`. Rust: `ItnOptions` with `denormalize_with`,
`denormalize_asr_with_options`, `Pool::denormalize_batch_with`; Python:
keyword arguments.

Gold set: `tests/gold/asr.tsv` (86 utterances, plain ones also tried
capitalized). Add your own transcripts there:
`spoken<TAB>expected[<TAB>options]`, options `drop`, `punct`, `vocab:W;W`.

## Judgement calls: flag_uncertain

```prolog
?- flag_uncertain("Sayfa 5. Sonra 05.06.2024'te 3-1 bitti.", S).
S = [span(6, 8, "5.", "read as a number ending the sentence; could be an ordinal", ordinal_or_sentence_end, warning),
     span(15, 25, "05.06.2024", "day and month could be swapped; day first assumed", date_order, warning), ...]
```

Categories: `ordinal_or_sentence_end`, `ordinal_by_noun_list`,
`time_or_number`, `range_or_score`, `date_order`, `roman_numeral`,
`unknown_acronym`, `decimal_point`, `currency_symbol`, `phone_number`,
`foreign_word`; severity `warning` or `info`. Offsets are UTF-8 bytes.
Rust `flag_uncertain` → `Vec<UncertainSpan>`, Python → list of dicts.

## Layout

```
trtn.pl            SWI front end (strings): normalize/2,3, denormalize/2, denormalize_asr/2,3,
                   tokenize/2, split_sentences/2, *_batch (concurrent_maplist)
tr_tn.pl           TN rules over tokens
tr_itn.pl          ITN and ASR mode
tr_tokens.pl       tokens for the rules; public tokenizer and sentence splitter (byte offsets)
tr_flag.pl         flag_uncertain: the judgement calls, with byte offsets
lib/tr_numbers.pl  cardinals, ordinals, suffix parsing, Roman numerals
lib/tr_chars.pl    Turkish case (I/ı, İ/i), vowel harmony, suffix rendering
lib/tr_lexicon.pl  units, currencies, abbreviations, letter names, acronyms, months, counted nouns
rust/              crate: Scryer engine (default), SWI engine (--features swi), pools, Python (--features python)
tests/             unit.pl, gold.pl + gold/*.tsv, corpus_gen.py, batch.pl, check_all.sh
```

Each file's `%% BEGIN SWI HEADER … %% END SWI HEADER` block holds the
module declaration; the Rust build drops it, since Scryer loads one flat
namespace.

## Tests

```console
sh tests/check_all.sh 1000        # all of the below
swipl -g run_tests -t halt tests/unit.pl     # 11 plunit tests
swipl tests/gold.pl                          # TN 165, ITN 90, ASR 154, flag 5 checks
python3 tests/corpus_gen.py 1000 7 > w.txt   # random written sentences in ITN style
swipl tests/batch.pl tn < w.txt > s.txt && swipl tests/batch.pl itn < s.txt | diff - w.txt   # round trip
cd rust && cargo test --release --features swi
python3 rust/python_smoke.py
```

Results: unit 11/11, gold 414/414, round trip ITN(TN(x)) = x on 7,000+
random sentences, and SWI, Scryer and Rust+SWI give identical output on
4,500 lines (TN, ITN, ASR, flag_uncertain).

Speed (one thread, warm): TN about 0.1 ms per sentence on SWI and 0.5 ms
on Scryer; ITN about 1 ms on SWI and 4 ms on Scryer. Pools scale with cores.

## Building

```console
cd rust
cargo build --release                       # Scryer only, no C dependencies
cargo build --release --features swi        # also SwiNormalizer (links libswipl; SWIPL_LIB_DIR)
maturin build --release                     # Python wheel (Scryer)
maturin build --release --features python,swi --auditwheel skip   # wheel with engine="swi"
```

## Limits

- No real-world corpus has been through it yet; the gold sets and the
  random corpus are made here. Real TTS text and ASR transcripts will find
  gaps.
- Ambiguity is settled by rules, not a model (`flag_uncertain` lists where):
  ordinal or sentence end, time or number, range or score, day/month order.
- Lexicons are hand-made: abbreviations, units, currencies and foreign words
  beyond the lists are left as written (add your own with `vocabulary`).
- ASR punctuation is a sentence-final mark and a capital only; there are no
  commas, and proper nouns are capitalized only through `asr_vocabulary`.
- Long-number style is fixed (dots from 10.000; "2 milyon" for round
  millions).
