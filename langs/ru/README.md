# ru-tn-prolog

Russian text normalization in Prolog: written text to spoken words (TN, for
TTS) with case and gender agreement, spoken words back to written text
(ITN), an ITN mode for speech recognizer output (ASR), a report of the
judgement calls TN makes (`flag_uncertain`), a tokenizer and a sentence
splitter.

The same `.pl` files run on SWI-Prolog and, inside Rust, on Scryer Prolog
(pure Rust) or embedded SWI-Prolog. Python bindings come from the Rust crate.

```console
$ swipl rutn.pl
?- normalize("Расстояние до 5 км, в 2024 году с 5 друзьями.", S).
S = "Расстояние до пяти километров, в две тысячи двадцать четвёртом году с пятью друзьями.".
?- denormalize("на пятом этаже в двадцать первом веке", T).
T = "на 5-м этаже в XXI веке".
?- denormalize_asr("встреча в половине третьего", T).
T = "встреча в 2:30".
```

```rust
let mut tn = ru_tn_prolog::Normalizer::new();          // Scryer; SwiNormalizer with --features swi
tn.normalize("Бюджет 5 млн руб.");                       // "Бюджет пять миллионов рублей."
tn.denormalize("пятнадцатого марта две тысячи двадцать четвёртого года");   // "15 марта 2024 года"
tn.denormalize_asr_with("ээ полторы тысячи рублей", true);  // "1500 руб."
tn.flag_uncertain("в 5 км");                             // [UncertainSpan { category: "case_by_preposition", .. }]
let pool = ru_tn_prolog::NormalizerPool::new(4);         // batches on threads
```

```python
import ru_tn_prolog as tn
n = tn.Normalizer()                          # tn.Normalizer(engine="swi") with the SWI wheel
n.normalize("5-7 кг", range_style="from_to")   # 'от пяти до семи килограммов'
n.denormalize_asr("сколько стоит", punctuate=True)   # 'Сколько стоит?'
tn.Pool(4).normalize_batch(texts)
```

## TN: written → spoken

| Written | Spoken |
|---|---|
| 5 кг · до 5 км · с 5 друзьями · о 3 проектах · при 25 градусах | пять килограммов · до пяти километров · с пятью друзьями · о трёх проектах · при двадцати пяти градусах |
| 1 неделя · 1 дочь · 2 книги · 21 год · 22 года · 2 сыновей | одна неделя · одна дочь · две книги · двадцать один год · двадцать два года · двух сыновей |
| в 2024 году · к 2030 году · 2024 г. · в 1990-х годах · 1941–1945 гг. | в две тысячи двадцать четвёртом году · к две тысячи тридцатому году · две тысячи двадцать четвёртый год · в тысяча девятьсот девяностых годах · … годы |
| 15.03.2024 · с 1 по 15 мая · к 1 сентября · 2024-03-15 | пятнадцатого марта две тысячи двадцать четвёртого года · с первого по пятнадцатое мая · к первому сентября |
| 21-й · 5-го · на 5-м этаже · на 3-ей неделе · на 45-м км · 1-е место | двадцать первый · пятого · на пятом этаже · на третьей неделе · на сорок пятом километре · первое место |
| XXI век · в XXI веке · Пётр I · Екатерина II · II мировая · Глава IV | двадцать первый век · в двадцать первом веке · Пётр Первый · Екатерина Вторая · вторая мировая · глава четыре |
| 5-летний · 100-летие · 2-комнатная · 2-х · 5-ти | пятилетний · столетие · двухкомнатная · двух · пяти |
| 12,50 руб. · $100 · €5 млн · 5 млн руб. · 12,6 млн · 99,99 € | двенадцать рублей пятьдесят копеек · сто долларов · пять миллионов евро · пять миллионов рублей · двенадцать целых шесть десятых миллиона · девяносто девять евро девяносто девять центов |
| 2,5% · 1,5 кг · 3,14159 · 3/4 | две целых пять десятых процента · одна целая пять десятых килограмма · три запятая один четыре один пять девять · три четвёртых |
| 50 м² · 100 км/ч · -5 °C · 150 л.с. · 21 тыс. | пятьдесят квадратных метров · сто километров в час · минус пять градусов Цельсия · сто пятьдесят лошадиных сил · двадцать одна тысяча |
| в 14:30 · с 9:00 до 18:00 · счёт 3:1 | в четырнадцать тридцать · с девяти ноль-ноль до восемнадцати ноль-ноль · счёт три один |
| +7 (495) 123-45-67 · 8-800-555-35-35 | плюс семь четыреста девяносто пять сто двадцать три сорок пять шестьдесят семь · восемь восемьсот … |
| т.е. · и т.д. · ул. · д. 5 · кв. 12 · см. · стр. 15 · г. Москва | то есть · и так далее · улица · дом пять · квартира двенадцать · смотри · страница пятнадцать · город Москва |
| ФСБ · ЦБ · ДТП · ООН · НАТО · Google · YouTube | эф эс бэ · цэ бэ · дэ тэ пэ · оон · нато · гугл · ютуб |

How a number gets its case: from the preposition before it (`до`, `от`,
`около`, `более` → genitive; `к` → dative; `через`, `на`, `за`, `по` →
accusative; `с` → instrumental, or genitive in "с … до/по"; `в` →
accusative before time words ("в 5 часов"), else prepositional; `о`, `при`
→ prepositional), otherwise nominative. Ordinals without a suffix agree with
the noun after them ("в 2024 году" → prepositional; "21 год" stays a count).
The noun after a number is counted (1 → singular, 2–4 → genitive singular,
5+ → genitive plural; oblique cases → plural). 1 and 2 take the gender of
the noun after them.

Options:

| Option | Values (default first) |
|---|---|
| `range_style` | `compact` "пять-семь килограммов" · `from_to` "от пяти до семи килограммов" |
| `date_case` | `gen` "пятнадцатого марта" · `nom` "пятнадцатое марта" (dates with no preposition) |
| `yo` | `true` "четвёртый" · `false` "четвертый" |
| `spell_acronyms` | `true` · `false` |
| `expand_abbreviations` | `true` · `false` |
| `foreign_words` | `true` ("Google" → "гугл") · `false` |
| `vocabulary` | your readings, checked first: `[Word-Reading]`; Rust `Vec<(String, String)>`; Python dict |

## ITN: spoken → written

Proposals for the next words are taken only if TN reads them back as the
same words, compared case-blind: number words by value in any case or
gender, other words by stem, ё = е. Written style: "5 км", "до 5 км",
"10%", "12,50 руб.", "$100", "€50", "5 млн руб.", "15 марта 2024 года",
"в 2024 году", "в 1990-х годах", "в 14:30", "5-м этаже" (ordinals from 10,
smaller ones before этаж, класс, место, …), "XXI век", "+7 495 123-45-67",
"2,5", "3/4", "2 + 2 = 4", "ФСБ", "ООН"; numbers from 10 000 with spaces.

Number words that are also other words, and single numbers below ten, stay
words unless a counted noun or unit follows: "он один", "три сильнее",
"первый раз" stay; "три книги" → "3 книги".

## ASR mode

| Spoken | Written |
|---|---|
| в половине третьего · четверть третьего · двадцать минут третьего | в 2:30 · 2:15 · 2:20 |
| без пятнадцати три · без четверти три | 2:45 |
| полтора часа · полторы тысячи рублей · два с половиной миллиона долларов · три с половиной километра | 1,5 часа · 1500 руб. · $2,5 млн · 3,5 км |
| восемь девять один два … (digit by digit) | 89123456789 |
| 5 тысяч рублей (digits from the recognizer) | 5000 руб. |
| э, ээ, мм, хм (`fillers(drop)`) | removed |
| сколько стоит · придёшь ли ты (`punctuate`) | Сколько стоит? · Придёшь ли ты? |
| тверской (`asr_vocabulary` Тверской) | Тверской |

Gold set: `tests/gold/asr.tsv`; add your transcripts as
`spoken<TAB>expected[<TAB>options]` (`drop`, `punct`, `vocab:W;W`).

## flag_uncertain

Categories: `case_by_preposition` (в, с, на, за, по take more than one
case), `gender_guess`, `ordinal_or_cardinal` (год, век), `date_case`,
`date_order`, `roman_numeral`, `abbreviation` (г., с.), `unknown_acronym`,
`range_or_score`, `foreign_word`; severity `warning` or `info`; UTF-8 byte
offsets.

## Layout

```
rutn.pl            SWI front end (strings)
ru_tn.pl           TN rules: cases, agreement, ordinals, dates, money, units
ru_itn.pl          ITN and ASR mode
ru_flag.pl         flag_uncertain
ru_tokens.pl       tokens, tokenizer, sentence splitter
lib/ru_numbers.pl  cardinals and ordinals in every case and gender, decimals, fractions, parsing
lib/ru_chars.pl    case, ё folding, look-alike Latin letters inside Cyrillic words
lib/ru_lexicon.pl  units and currencies with declension classes, prepositions, abbreviations,
                   letter names, acronyms, months, counted nouns, foreign words
rust/              crate (Scryer default, --features swi, --features python)
tests/             unit.pl, gold.pl + gold/*.tsv, corpus_gen.py, batch.pl, check_all.sh
```

## Tests

`sh tests/check_all.sh 1000` runs everything. Results: unit 9/9, gold
244/244 (TN 103, ITN 92, ASR 47 with capitalized variants, flag 2), round trip
ITN(TN(x)) = x on 2,200 random sentences, and SWI, Scryer and Rust+SWI give
identical output on 4,300 lines (TN, ITN, ASR, flag_uncertain).

Speed (one thread, warm): TN about 0.2 ms per sentence on SWI and 1 ms on
Scryer; ITN about 2 ms on SWI and 10 ms on Scryer.

## Limits

- Case comes from the preposition before a number; a verb that governs a
  case ("достиг 5 км") is not seen, so the number is nominative there
  (`flag_uncertain` does not mark it). Animate
  accusative ("видел 2 кошек") is only recognised before -ов/-ев/-ей.
- Gender of 1/2 before an unknown noun is guessed from its ending.
- Abbreviations are expanded in the nominative ("в г. Казани" → "в город
  Казани").
- No real-world corpus has been through it yet; the gold sets and the random
  corpus are made here.
