# pl-tn-prolog

Polish text normalization in Prolog: written text to spoken words (TN, for
TTS) with case and gender agreement, spoken words back to written text (ITN),
an ITN mode for speech recognizer output (ASR), a report of the judgement
calls TN makes (`flag_uncertain`), a tokenizer and a sentence splitter.

The same `.pl` files run on SWI-Prolog and, inside Rust, on Scryer Prolog
(pure Rust) or embedded SWI-Prolog. Python bindings come from the Rust crate.

```console
$ swipl pltn.pl
?- normalize("Z 5 osobami o 14:30, w 2024 roku.", S).
S = "Z pięcioma osobami o czternastej trzydzieści, w dwa tysiące dwudziestym czwartym roku.".
?- denormalize("kosztuje dwanaście złotych pięćdziesiąt groszy", T).
T = "kosztuje 12,50 zł".
?- denormalize_asr("za kwadrans piąta", T).
T = "4:45".
```

```rust
let mut tn = pl_tn_prolog::Normalizer::new();           // Scryer; SwiNormalizer with --features swi
tn.normalize("Przyszło 2 studentów i 3 dzieci.");        // "Przyszło dwóch studentów i troje dzieci."
tn.denormalize_asr_with("yyy półtorej godziny", true);   // "1,5 godziny"
let pool = pl_tn_prolog::NormalizerPool::new(4);
```

```python
import pl_tn_prolog as tn
n = tn.Normalizer()                                  # tn.Normalizer(engine="swi") with the SWI wheel
n.normalize("5-7 kg", range_style="compact")         # 'pięć-siedem kilogramów'
n.denormalize_asr("ile to kosztuje", punctuate=True) # 'Ile to kosztuje?'
n.flag_uncertain("w 5 km")                           # [{'category': 'case_by_preposition', ...}]
```

## TN: written → spoken

Numbers agree with what is around them:

| Written | Spoken | |
|---|---|---|
| do 5 km · z 5 osobami · przy 20°C | do pięciu kilometrów · z pięcioma osobami · przy dwudziestu stopniach Celsjusza | case from the preposition |
| 2 osoby · 2 łazienki · 1 osoba · Z 1 osobą · 1 dolara | dwie osoby · dwie łazienki · jedna osoba · Z jedną osobą · jednego dolara | gender (and case) from the noun |
| 2 studentów · 5 studentów · 3 dzieci | dwóch studentów · pięciu studentów · troje dzieci | masculine personal, collective numerals |
| 21 lat · 22 lata · 12 lat · 2 mln zł · 101 kandydatów | dwadzieścia jeden lat · dwadzieścia dwa lata · dwanaście lat · dwa miliony złotych · stu jeden kandydatów | the counted noun |
| 120 m² · 150 KM · 3% | sto dwadzieścia metrów kwadratowych · sto pięćdziesiąt koni mechanicznych · trzy procent | units |
| 12,50 zł · 4,20 zł · $100 · €5 mln · 50 gr | dwanaście złotych pięćdziesiąt groszy · cztery złote dwadzieścia groszy · sto dolarów · pięć milionów euro · pięćdziesiąt groszy | money |
| 2,5 kg · 3,05 · 1/2 · 3/4 · 5/8 | dwa przecinek pięć kilograma · trzy przecinek zero pięć · jedna druga · trzy czwarte · pięć ósmych | decimals, fractions |

Ordinals:

| Written | Spoken |
|---|---|
| w 2024 roku · 1945 r. · z 2023 r. · w 2000 roku | w dwa tysiące dwudziestym czwartym roku · tysiąc dziewięćset czterdziesty piąty rok · z dwa tysiące dwudziestego trzeciego roku · w dwutysięcznym roku |
| 15 marca 1990 r. · 15.03.2024 · od 1 do 15 maja | piętnastego marca tysiąc dziewięćset dziewięćdziesiątego roku · piętnastego marca dwa tysiące dwudziestego czwartego roku · od pierwszego do piętnastego maja |
| na 3. piętrze · 1-go maja · 2-gi raz · na 3 piętrze | na trzecim piętrze · pierwszego maja · drugi raz · na trzecim piętrze |
| w latach 90. · lata 80. · lata 90-te | w latach dziewięćdziesiątych · lata osiemdziesiąte · lata dziewięćdziesiąte |
| XXI wiek · w XX w. · Jan Paweł II · Elżbieta II · w rozdziale IV | dwudziesty pierwszy wiek · w dwudziestym wieku · Jan Paweł Drugi · Elżbieta Druga · w rozdziale czwartym |
| 14:30 · o 8:00 · przed 9:15 · od 8:00 do 16:00 | czternasta trzydzieści · o ósmej · przed dziewiątą piętnaście · od ósmej do szesnastej |

And: "5-letni" → "pięcioletni", "2-pokojowe" → "dwupokojowe", "5-7 osób" → "od pięciu do siedmiu
osób", "3:1" → "trzy do jednego", "2x3 m" → "dwa na trzy metry", "+48 123 456 789", "-5°C",
"1 250 000", "COVID-19", "z udziałem 3 samochodów" → "trzech samochodów", "w 23. i 87. minucie" →
"w dwudziestej trzeciej i osiemdziesiątej siódmej minucie", abbreviations declined after a
preposition ("na ul. Długiej" → "na ulicy Długiej", "o godz. 20:00" → "o godzinie dwudziestej"),
"np.", "itd.", "nr", "dr", "prof.", "m.in.", "tj.", "PKP" →
"pe ka pe", "ZUS" → "zus", "NFZ" → "en ef zet", e-mail and web addresses ("małpa", "kropka"),
"Google" → "gugl".

Options:

| Option | Values (default first) |
|---|---|
| `range_style` | `from_to` "od pięciu do siedmiu kilogramów" · `compact` "pięć-siedem kilogramów" |
| `date_case` | `gen` "piętnastego marca" · `nom` "piętnasty marca" (dates without a preposition) |
| `spell_acronyms` | `true` · `false` |
| `expand_abbreviations` | `true` · `false` |
| `foreign_words` | `true` · `false` |
| `vocabulary` | your readings, checked first: `[Word-Reading]`; Rust `Vec<(String, String)>`; Python dict |

## ITN: spoken → written

Proposals are taken only if TN reads them back (with the word before and
after) as the same words, compared leniently: number words by value in any
case or gender ("pięciu" = "pięć"), ordinals by value, other words by stem.
Written style: "5 km", "10%", "2,5%", "-10°C", "100 km/h", "120 m²", "12,50 zł",
"50 gr", "$100", "€5 mln", "5 mln zł", "2000 osób", "1 250 000", "15 marca 2024 roku",
"w 2024 roku", "w latach 90.", "w XXI wieku", "na 3. piętrze", "o 14:30",
"od 8:00 do 16:00", "od 5 do 7 kg", "wynik 3:1", "3/4", "2 + 2 = 4",
"+48 123 456 789", "PKO", "ZUS".

Single number words below ten stay words unless a counted noun or unit
follows ("jeden z nich", "mam trzy koty" stay; "trzy razy" → "3 razy");
"jeden/jedna" stays a word.

## ASR mode

| Spoken | Written |
|---|---|
| wpół do trzeciej · za kwadrans piąta · kwadrans po drugiej · dwadzieścia po trzeciej · za dziesięć siódma | 2:30 · 4:45 · 2:15 · 3:20 · 6:50 |
| półtorej godziny · trzy i pół kilometra · półtora miliona złotych · dwa i pół tysiąca złotych | 1,5 godziny · 3,5 km · 1,5 mln zł · 2500 zł |
| pięć zero jeden dwa trzy cztery pięć sześć siedem (digit by digit) | 501234567 |
| mieszka tu 5 tysięcy osób (digits from the recognizer) | mieszka tu 5000 osób |
| yyy, eee, hmm, mmm (`fillers(drop)`) | removed |
| czy przyjdziesz jutro · ile to kosztuje (`punctuate`) | Czy przyjdziesz jutro? · Ile to kosztuje? |
| kowalsky · warszawą · kowalskim (`asr_vocabulary` Kowalski, Warszawa) | Kowalski · Warszawą · Kowalskim (inflected forms keep their ending) |

Gold set: `tests/gold/asr.tsv`; add your transcripts as
`spoken<TAB>expected[<TAB>options]` (`drop`, `punct`, `vocab:W;W`).

## flag_uncertain

Categories: `case_by_preposition` (w, na, o, po, z, za take more than one case),
`gender_guess`, `masculine_personal`, `ordinal_or_cardinal`, `date_case`,
`date_order`, `roman_numeral`, `abbreviation` (dr, s., os.), `unknown_acronym`,
`range_or_score`, `foreign_word`; severity `warning` or `info`; UTF-8 byte offsets.

## Layout

```
pltn.pl            SWI front end (strings)
pl_tn.pl           TN rules
pl_itn.pl          ITN and ASR mode
pl_flag.pl         flag_uncertain
pl_tokens.pl       tokens, tokenizer, sentence splitter
lib/pl_numbers.pl  cardinals (5 genders, 6 cases), collective numerals, ordinals, decimals, fractions, parsing, Roman numerals
lib/pl_chars.pl    case, letters, input clean-up (decomposed diacritics)
lib/pl_lexicon.pl  noun paradigms, units, currencies, prepositions, abbreviations, acronyms, months, counted and masculine personal nouns
rust/              crate (Scryer default, --features swi, --features python)
tests/             unit.pl, gold.pl + gold/*.tsv, corpus_gen.py, batch.pl, check_all.sh
```

## Tests

`sh tests/check_all.sh 1000` runs everything. Results: unit 10/10, gold
223/223 (TN 81, ITN 101, ASR 40 with capitalized variants, flag 1), round trip
ITN(TN(x)) = x on 1,000 random sentences, and SWI, Scryer and Rust+SWI give
identical output on every mode.

Speed (one thread, 1,000 corpus lines, startup included): TN about 0.3 ms per
sentence on SWI and 1 ms on Scryer; ITN about 1.9 ms on SWI and 6 ms on Scryer.

## Limits

- Gender is guessed from the noun's ending plus word lists (feminine plurals,
  masculine personal nouns, collective nouns); unknown nouns can get the
  wrong form ("2 …ki" is feminine). `flag_uncertain` marks these.
- Prepositions with two cases (w, na, o, po, z, za) are decided by what follows
  (a time, a noun ending), not by the verb.
- Decimals are read "dwa przecinek pięć", not "dwa i pół" / "dwie i pół dziesiątej".
- No real-world corpus has been through it yet; the gold sets and the random
  corpus are made here.
