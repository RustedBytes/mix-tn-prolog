# mix-tn-prolog

Code-switched text normalization: Ukrainian, Russian, Turkish, English and
Polish in one text. It provides TN (written → spoken), ITN (spoken → written),
an ITN mode for speech recognizer output (ASR), `flag_uncertain`, a tokenizer
and a sentence splitter. Everything is written in Prolog and runs on
SWI-Prolog, or from Rust/Python on Scryer Prolog or embedded SWI-Prolog.

```console
$ swipl mixtn.pl
?- normalize("Встреча в 14:30, then we go to the cinema at 7 pm.", S).
S = "Встреча в четырнадцать тридцать, then we go to the cinema at seven p m.".
?- normalize("Ціна 250 грн, а в Польщі це 30 zł.", S).
S = "Ціна двісті п'ятдесят гривень, а в Польщі це trzydzieści złotych.".
?- denormalize("mam spotkanie o piętnastej потом поеду домой", T).
T = "mam spotkanie o 15:00 потом поеду домой".
?- denormalize_asr([fillers(drop), punctuate(true)], "um can you call me at half past three а потом в семь вечера", T).
T = "Can you call me at 3:30 а потом в 7 вечера?".
?- segments("I paid 100 złotych za bilet.", S).
S = [seg(en, 0, 6, "I paid", true), seg(pl, 7, 29, "100 złotych za bilet.", true)].
```

```rust
let mut tn = mix_tn_prolog::Mix::new();                     // Scryer; SwiMix with --features swi
tn.normalize("Toplantı saat 10'da başlıyor, but I will be late by 15 minutes.");
// "Toplantı saat onda başlıyor, but I will be late by fifteen minutes."
let o = mix_tn_prolog::MixOptions::languages(&[Lang::Ru, Lang::En]);   // only these may occur
tn.segments_with("Встреча at 5 pm", &o);
```

```python
import mix_tn_prolog as mix
n = mix.Normalizer()                       # engine="swi" with the SWI wheel; languages=["ru","en"]; foreign_words="host"
n.normalize("Мы купили 5 kg яблок и 2 л молока.")           # 'Мы купили пять килограммов яблок и два литра молока.'
n.normalize("5-7 кг", ru={"range_style": "from_to"})        # options for one language
n.denormalize_asr("ээ сколько стоит a ticket", drop_fillers=True, punctuate=True)   # 'Сколько стоит a ticket?'
n.segments("Bugün hava çok güzel. Today is a nice day. Сегодня хорошая погода.")
mix.Pool(4).normalize_batch(texts)
```

## How it works

1. `mix_lang.pl` splits the text into stretches of one language:
   - Every word gets a cost for every language. The cost comes from:
     - its script;
     - its letters: і ї є ґ and the apostrophe for Ukrainian; ы э ъ ё for Russian;
       ą ę ł ś ż ć ń ó for Polish; ğ ı ş ç ö ü for Turkish;
     - its endings: -лось/-ется for Russian against -лося/-ється for Ukrainian;
       -ów/-ych for Polish; -yor/-lar/-dı for Turkish; -ing/-tion/th for English;
     - about 200 common words per language.
   - Viterbi finds the cheapest labelling. Each switch of language has a cost:
     lower at a sentence end, a little lower at a comma.
2. Numbers and symbols between two languages go with the next word ("paid 100
   złotych" → Polish "sto złotych"). They stay with the word before when a
   comma or a sentence end follows them ("в 14:30, then" → Russian).
3. Some Latin words count as no language. They join whatever surrounds them:
   - units and codes after a number ("5 kg", "100 USD", "12 млрд USD");
   - Roman numerals ("XXI");
   - all-caps acronyms ("IT", "ISBN");
   - short words glued to digits ("IPv6", "5G").
4. Each stretch goes to its language's library, and the original spaces are
   kept between the stretches.
5. If a short Latin stretch with no evidence of its own sits inside other text
   ("iPhone", "Warsaw"), English reads it.

Options (Prolog `Key=Value`; Rust `MixOptions`; Python keyword arguments):

| Option | Values |
|---|---|
| `languages` | the languages that may occur, default `[uk,ru,tr,en,pl]`. Fewer is more accurate. |
| `default_language` | for text with no evidence (default: the first language) |
| `foreign_words` | `switch` (default): Latin words in Cyrillic text become their own stretch (English, Polish, Turkish). `host`: a word or two stay in the Cyrillic language, and its lexicon reads them ("iPhone" → "айфон"). |
| `uk=[...]`, `ru=[...]`, `tr=[...]`, `en=[...]`, `pl=[...]` | options passed to one language's normalizer (see that library's README) |
| `fillers(drop)`, `punctuate(true)`, `asr_vocabulary(Words)` | ASR mode. Hesitations of every language are removed ("um", "yyy", "ээ", "е-е", "ııı"). A question is detected from the first stretch's language. |

`flag_uncertain` returns every language's own spans, at their place in the
whole text. It adds a `language_guess` span for each stretch whose language
came only from the context or the default.

## Layout

```
mixtn.pl        SWI front end; the dispatch to the languages (chars level: mx_tn_chars, mx_itn_chars, mx_flag_chars)
mix_lang.pl     language segmentation, ASR fillers and punctuation, tokenizer, sentence splitter (SWI and Scryer)
langs/uk ru tr en pl   the five libraries (with their own tests and crates)
rust/           crate: Scryer (one machine per language, loaded on first use), --features swi, --features python
tests/          unit.pl, gold.pl + gold/*.tsv, corpus_gen.py, batch.pl, check_all.sh
```

Changes to the bundled libraries:
- **Russian:** reads Latin unit symbols after numbers ("5 kg" → "пять килограммов").
- **English:** ITN accepts "pm"/"am" written as one word ("at seven pm" → "at 7 p.m.").

- **Ukrainian:** ordinal suffixes "-ю", "-ї", "-і", "-ої", "-ого", "-ому", "-ий" ("15-ю" → "п'ятнадцятою", "880-ої" → "вісімсот вісімдесятої"; before, these were glued into one word); Latin Roman numerals in the locative ("в XXI столітті" → "в двадцять першому столітті"); times in the genitive after з/до/від/після; "до 107 км," expands the unit; "сорока одного кілометра"; ITN keeps "45 млн" and "45 млн грн".
- **English:** a year before a comma after a year preposition is read as a year; "1,992" is never a year; ITN gives "2nd floor".
- **Polish:** ITN converts a lone hour of 13 or more after po/przed/od/do/około.

The same changes are in the separate source folders of each library.

### Number words

Spoken numbers carry most of the language evidence in ASR text, so the router
has a table of number words (`mx_numw/2`, about 1,000 words) built from each
library's own TN output by `tests/numwords_gen.py`. A number word only one
language writes ("шестьдесят", "onuncu", "stu") counts for that language. A
switch between two words that can be one number in some language costs
more, so "до ста двадцати двух километров" is not cut after "ста", and on a
near tie a spoken number goes with the word after it, as a written number does.

## Tests

`sh tests/check_all.sh 300` runs everything.

- **Unit tests:** 15/15.
- **Gold sets:** 75/75 (TN 18, ITN 21, ASR 16, segments 18, flag 2).
- **Round trip:** ITN(TN(x)) = x for 293 of 300 random code-switched lines. These lines are 2–3 sentences from different languages; some are joined inside one sentence with a comma. The sentences are ones each language's own library round-trips. The remaining lines are mostly stretches with no evidence at all, which could be either language (a Ukrainian sentence of words Russian shares).
- **Stress test** (`tests/stress_gen.py N SEED | swipl tests/stress.pl`): lines of 2–3 clauses in different languages, each clause labelled. The mixed output must equal each clause normalized alone with its own language. On 3,000 lines (seed 9): languages right 2,721 (91%); on lines whose every clause has evidence of its language on its own, 2,609/2,613 (99.8%). Mixed ITN 3,000/3,000, mixed ASR 3,000/3,000. On a fresh 3,000 lines (seed 77): mixed ITN 3,000/3,000, mixed ASR 2,998/3,000. The misses are clauses that are the same in two languages ("До 25 км", "Do 5 km").
- **Fuzz** (`tests/fuzz.py N | swipl tests/fuzz.pl`): 6,000 random and edge-case strings (empty text, bare punctuation, mixed scripts, odd quotes, long digits) through every mode with a time limit: no failures, errors or timeouts.
- **Engine parity:** the SWI front end, Rust+Scryer and Rust+SWI give identical output on every mode (TN, ITN, ASR, flag, segments): the gold and round-trip lines, 800 stress lines and 1,000 fuzz lines.

Speed, measured on lines of 2–3 sentences:

| Engine | TN per line | ITN per line | Loading all five languages |
|---|---|---|---|
| Rust+SWI | about 4 ms | about 17 ms | 0.7 s |
| Rust+Scryer | about 15 ms | about 50 ms | 3.4 s |

## Limits

- **Language identification uses rules, not a trained model.** Short stretches
  with no telling letters or words take the language of their context. This
  is hardest between Ukrainian and Russian ("Там 19:33" could be either) and
  for Polish or Turkish words without diacritics. Pass `languages=[...]`
  when you know which languages can occur. `flag_uncertain` marks the guesses.
- **A number between two languages goes with the next word** unless
  punctuation separates them. This is wrong when the next word starts a new
  phrase in the other language ("Він 12:20 Raporda ...").
- **Each stretch is normalized on its own,** so agreement across a switch is
  not checked.
- **The test text is generated.** The test sentences come from each language's
  own generator; no real-world code-switched text has been through the library yet.
