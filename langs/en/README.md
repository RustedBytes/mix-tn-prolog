# en-tn-prolog

English text normalization in Prolog: written text to spoken words (TN, for
TTS), spoken words back to written text (ITN), an ITN mode for speech
recognizer output (ASR), a report of the judgement calls TN makes
(`flag_uncertain`), a tokenizer and a sentence splitter.

The same `.pl` files run on SWI-Prolog and, inside Rust, on Scryer Prolog
(pure Rust) or embedded SWI-Prolog. Python bindings come from the Rust crate.

```console
$ swipl entn.pl
?- normalize("I paid $1.50 at 3:30 pm on March 15, 2024.", S).
S = "I paid one dollar and fifty cents at three thirty p m on March fifteenth, twenty twenty four.".
?- denormalize("revenue grew twelve point five percent to one point two billion dollars", T).
T = "revenue grew 12.5% to $1.2 billion".
?- denormalize_asr("the train leaves at quarter to five", T).
T = "the train leaves at 4:45".
```

```rust
let mut tn = en_tn_prolog::Normalizer::new();          // Scryer; SwiNormalizer with --features swi
tn.normalize("Henry VIII died in 1547.");               // "Henry the eighth died in fifteen forty seven."
tn.denormalize_asr_with("um a hundred dollars", true);  // "$100"
let pool = en_tn_prolog::NormalizerPool::new(4);
```

```python
import en_tn_prolog as tn
n = tn.Normalizer()                        # tn.Normalizer(engine="swi") with the SWI wheel
n.normalize("105", and_style="uk")         # 'one hundred and five'
n.denormalize_asr("what time is it", punctuate=True)   # 'What time is it?'
n.flag_uncertain("Due 03/04/2024")         # [{'category': 'date_order', ...}]
```

## TN: written → spoken

| Written | Spoken |
|---|---|
| 1,250,000 · 3.14159 · .5 · 21st · 2nd | one million two hundred fifty thousand · three point one four one five nine · point five · twenty first · second |
| $1.50 · $5M · $3.2B · $1.2 billion · €20 · £20 · 20¢ · 100 USD | one dollar and fifty cents · five million dollars · three point two billion dollars · one point two billion dollars · twenty euros · twenty pounds · twenty cents · one hundred dollars |
| 12.5% · 5 kg · 65 mph · 25°C · -5°F · 6'2" · 1 mile | twelve point five percent · five kilograms · sixty five miles per hour · twenty five degrees Celsius · minus five degrees Fahrenheit · six feet two inches · one mile |
| in 1990 · 1905 · 2005 · 2024 · the 1990s · the 2000s | in nineteen ninety · nineteen oh five · two thousand five · twenty twenty four · the nineteen nineties · the two thousands |
| March 15, 2024 · Jan. 5, 1980 · 15 March 2024 · 3/15/2024 · 2024-03-15 | March fifteenth, twenty twenty four · January fifth, nineteen eighty · the fifteenth of March twenty twenty four |
| 3:30 pm · 5pm · 10:00 · 10:05 · 2 p.m. | three thirty p m · five p m · ten o'clock · ten oh five · two p m |
| 1/2 · 3/4 · 2 1/2 · 5-10 · 3-1 · 3:2 · 2x4 | one half · three quarters · two and a half · five to ten · three to one · three to two · two by four |
| (555) 123-4567 · 1-800-555-1234 · +1 … | five five five, one two three, four five six seven · one, eight zero zero, … |
| Henry VIII · World War II · Chapter IV | Henry the eighth · World War two · Chapter four |
| Dr. Smith · Elm St. · St. Louis · Mr. · etc. · e.g. · No. 1 · U.S. | doctor Smith · Elm street · saint Louis · mister · et cetera · for example · number one · u s |
| FBI · NASA · JPEG · COVID-19 · Q3 | f b i · nasa · jay peg · covid nineteen · q three |
| john@example.com · www.example.com | john at example dot com · w w w dot example dot com |
| 2 + 2 = 4 · #1 · & | two plus two equals four · number one · and |

A four-digit number from 1100 to 2099 is read as a year after "in",
"since", "by", "of", "from" … , at the start of a sentence, or before a
full stop; at the start of a sentence before a plural noun it is a quantity
("2024 people" → "two thousand twenty four people").

Options:

| Option | Values (default first) |
|---|---|
| `and_style` | `us` "one hundred five" · `uk` "one hundred and five" |
| `date_order` | `mdy` "03/04/2024" = March fourth · `dmy` = the third of April ("15.03.2024" is always day first) |
| `spell_acronyms` | `true` · `false` |
| `expand_abbreviations` | `true` · `false` |
| `vocabulary` | your readings, checked first: `[Word-Reading]`; Rust `Vec<(String, String)>`; Python dict |

## ITN: spoken → written

Proposals are taken only if TN reads them back (with the word before and
after) as the same words. Written style: "$25", "$1.50", "$0.50", "$5
million", "€20", "12.5%", "5 kg", "65 mph", "25°C", "March 15, 2024", "15
March 2024", "in 1990", "the 1990s", "21st", "3:30 p.m.", "10:00", "(555)
123-4567", "1-800-555-1234", "1/2", "2 1/2", "5-10 km", "2 + 2 = 4",
"6'2\"", "-5", "john@example.com", "FBI", "NASA"; numbers from 10,000 with
commas. "pounds" is read as weight (lb).

Single number words below ten stay words unless a unit, currency or counted
noun follows ("i have three kids", "one of them" stay; "three dollars" →
"$3"); ordinals below tenth stay words ("the second Amendment").

## ASR mode

| Spoken | Written |
|---|---|
| half past three · quarter to five · a quarter past two · ten past six · ten to five | 3:30 · 4:45 · 2:15 · 6:10 · 4:50 |
| a hundred dollars · twenty five dollars | $100 · $25 |
| oh seven double eight nine one two three … (digit by digit, "oh", "double", "triple") | 07889123456 |
| five five five one two three four five six seven | (555) 123-4567 |
| 5 dollars · 5 thousand dollars (digits from the recognizer) | $5 · $5000 |
| uh, um, er, hmm (`fillers(drop)`) | removed |
| what time is it · do you want … (`punctuate`) | What time is it? · Do you want …? |
| microsft (`asr_vocabulary` Microsoft) | Microsoft |

Gold set: `tests/gold/asr.tsv`; add your transcripts as
`spoken<TAB>expected[<TAB>options]` (`drop`, `punct`, `vocab:W;W`).

## flag_uncertain

Categories: `year_or_number`, `date_order`, `abbreviation` (Dr., St.),
`roman_numeral`, `range_or_score`, `currency_symbol`, `unit_or_word`
("5 m"), `unknown_acronym`; severity `warning` or `info`; UTF-8 byte offsets.

## Layout

```
entn.pl            SWI front end (strings)
en_tn.pl           TN rules
en_itn.pl          ITN and ASR mode
en_flag.pl         flag_uncertain
en_tokens.pl       tokens, tokenizer, sentence splitter
lib/en_numbers.pl  cardinals, ordinals, years, decimals, fractions, parsing, Roman numerals
lib/en_chars.pl    case, look-alike letters
lib/en_lexicon.pl  units, currencies, abbreviations, acronyms, months, counted nouns
rust/              crate (Scryer default, --features swi, --features python)
tests/             unit.pl, gold.pl + gold/*.tsv, corpus_gen.py, batch.pl, check_all.sh
```

## Tests

`sh tests/check_all.sh 1000` runs everything. Results: unit 9/9, gold
155/155 (TN 56, ITN 52, ASR 46 with capitalized variants, flag 1), round trip
ITN(TN(x)) = x on 2,200 random sentences, and SWI, Scryer and Rust+SWI give
identical output on 4,200 lines.

Speed (one thread, 1,000 corpus lines, startup included): TN about 0.3 ms per
sentence on SWI and 0.8 ms on
Scryer; ITN about 2.6 ms on SWI and 12 ms on Scryer.

## Limits

- Years vs quantities, Dr./St., month/day order and Roman numerals are rule
  decisions (`flag_uncertain` lists them).
- "pounds" in ITN is weight; "£" in TN is read "pounds".
- No real-world corpus has been through it yet; the gold sets and the random
  corpus are made here.
