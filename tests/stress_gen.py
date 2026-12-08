"""Labelled code-switched sentences for tests/stress.pl.

Every line is Lang <TAB> Clause [<TAB> Separator <TAB> Lang <TAB> Clause ...]:
clauses in a known language, joined inside a sentence (", ", " — ", ": ",
" (" ... ")") or as separate sentences. The checker compares the mixed
library's output with each clause done alone by its own language.
    python3 tests/stress_gen.py N SEED > stress.tsv"""
import random, sys

R = random.Random()

def n(a, b): return str(R.randint(a, b))
def many(a, b):
    """A count that takes the genitive plural in uk/ru/pl (5-20, x5-x9, x0)."""
    while True:
        k = R.randint(a, b)
        if k % 10 in (0, 5, 6, 7, 8, 9) or 11 <= k % 100 <= 14:
            return str(k)

TR_UNITS = ["", "bir", "iki", "üç", "dört", "beş", "altı", "yedi", "sekiz", "dokuz"]
TR_TENS = ["", "on", "yirmi", "otuz", "kırk", "elli"]
def tr_last_word(k):
    return TR_UNITS[k % 10] if k % 10 else TR_TENS[k // 10]
def tr_suffix(word, base):
    """Locative "da"/"de"/"ta"/"te" (base "da") or ablative (base "dan")."""
    v = [c for c in word if c in "aeıioöuü"][-1]
    a = "a" if v in "aıou" else "e"
    d = "t" if word[-1] in "fstkçşhp" else "d"
    return d + a + base[2:]
def tr_time(base):
    h, m = R.randint(7, 22), R.choice([0, 15, 30, 45, 5, 50])
    last = tr_last_word(m) if m else tr_last_word(h)
    return f"{h}:{m:02d}'{tr_suffix(last, base)}"
def big(): return f"{R.randint(10, 999)} {R.randint(100, 999)}"
def dec(sep=","): return f"{R.randint(1, 99)}{sep}{R.randint(1, 9)}"
def hm(): return f"{R.randint(7, 22)}:{R.choice(['00', '15', '30', '45', '05', '50'])}"
def year(): return str(R.randint(1950, 2030))
def dmy(): return f"{R.randint(1, 28):02d}.{R.randint(1, 12):02d}.{year()}"

UK_M = "січня лютого березня квітня травня червня липня серпня вересня жовтня листопада грудня".split()
RU_M = "января февраля марта апреля мая июня июля августа сентября октября ноября декабря".split()
PL_M = "stycznia lutego marca kwietnia maja czerwca lipca sierpnia września października listopada grudnia".split()
TR_M = "Ocak Şubat Mart Nisan Mayıs Haziran Temmuz Ağustos Eylül Ekim Kasım Aralık".split()
EN_M = "January February March April May June July August September October November December".split()

T = {
"uk": [
 lambda: f"зустріч о {hm()}",
 lambda: f"ціна {n(10, 999)} грн",
 lambda: f"я живу в Києві з {year()} року",
 lambda: f"це коштує {n(100, 9999)} гривень",
 lambda: f"до {n(5, 500)} км",
 lambda: f"температура {n(1, 35)} °C",
 lambda: f"він народився {n(1, 28)} {R.choice(UK_M)} {year()} року",
 lambda: f"на {n(2, 20)}-му поверсі",
 lambda: f"зростання на {n(1, 60)}%",
 lambda: f"у нас {many(5, 40)} працівників",
 lambda: f"дзвоніть після {hm()}",
 lambda: f"тиждень тому я купив {n(2, 9)} кг яблук",
 lambda: f"будь ласка, приходьте завтра",
 lambda: f"дякую за допомогу",
 lambda: f"це дуже добре",
 lambda: f"ми чекали {many(5, 50)} хвилин",
 lambda: f"в XXI столітті",
 lambda: f"бюджет {n(2, 90)} млн грн",
],
"ru": [
 lambda: f"встреча в {hm()}",
 lambda: f"цена {n(10, 999)} руб.",
 lambda: f"я живу в Москве с {year()} года",
 lambda: f"это стоит {n(100, 9999)} рублей",
 lambda: f"до {n(5, 500)} км",
 lambda: f"температура {n(1, 35)} °C",
 lambda: f"он родился {n(1, 28)} {R.choice(RU_M)} {year()} года",
 lambda: f"на {n(2, 20)}-м этаже",
 lambda: f"рост на {n(1, 60)}%",
 lambda: f"у нас {many(5, 40)} сотрудников",
 lambda: f"звоните после {hm()}",
 lambda: f"неделю назад я купил {n(2, 9)} кг яблок",
 lambda: f"пожалуйста, приходите завтра",
 lambda: f"спасибо за помощь",
 lambda: f"это очень хорошо",
 lambda: f"мы ждали {many(5, 50)} минут",
 lambda: f"в XXI веке",
 lambda: f"бюджет {n(2, 90)} млн руб.",
],
"pl": [
 lambda: f"spotkanie o {hm()}",
 lambda: f"cena {n(10, 999)} zł",
 lambda: f"mieszkam w Krakowie od {year()} roku",
 lambda: f"to kosztuje {n(100, 9999)} złotych",
 lambda: f"do {n(5, 500)} km",
 lambda: f"temperatura {n(1, 35)}°C",
 lambda: f"urodził się {n(1, 28)} {R.choice(PL_M)} {year()} roku",
 lambda: f"na {n(2, 20)}. piętrze",
 lambda: f"wzrost o {n(1, 60)}%",
 lambda: f"mamy {many(5, 40)} pracowników",
 lambda: f"dzwoń po {hm()}",
 lambda: f"tydzień temu kupiłem {n(2, 9)} kg jabłek",
 lambda: f"proszę, przyjdź jutro",
 lambda: f"dziękuję za pomoc",
 lambda: f"to jest bardzo dobre",
 lambda: f"czekaliśmy {many(5, 50)} minut",
 lambda: f"w XXI wieku",
 lambda: f"budżet {n(2, 90)} mln zł",
],
"tr": [
 lambda: f"toplantı saat {tr_time('da')}",
 lambda: f"fiyatı {n(10, 999)} TL",
 lambda: f"{year()} yılından beri İstanbul'da yaşıyorum",
 lambda: f"bu {n(100, 9999)} lira tutuyor",
 lambda: f"{n(5, 500)} km kaldı",
 lambda: f"sıcaklık {n(1, 35)} derece",
 lambda: f"{n(1, 28)} {R.choice(TR_M)} {year()} tarihinde doğdu",
 lambda: f"{n(2, 20)}. katta oturuyor",
 lambda: f"yüzde {n(1, 60)} artış",
 lambda: f"{n(5, 40)} çalışanımız var",
 lambda: f"saat {tr_time('dan')} sonra arayın",
 lambda: f"geçen hafta {n(2, 9)} kg elma aldım",
 lambda: f"lütfen yarın gelin",
 lambda: f"yardımın için teşekkürler",
 lambda: f"bu çok güzel",
 lambda: f"{n(5, 50)} dakika bekledik",
 lambda: f"bütçe {n(2, 90)} milyon TL",
],
"en": [
 lambda: f"the meeting is at {R.randint(1, 12)} pm",
 lambda: f"it costs ${n(10, 999)}",
 lambda: f"I have lived in London since {year()}",
 lambda: f"we paid ${n(100, 9999)} for it",
 lambda: f"up to {n(5, 500)} km",
 lambda: f"the temperature is {n(1, 35)}°C",
 lambda: f"she was born on {R.choice(EN_M)} {n(1, 28)}, {year()}",
 lambda: f"on the {R.choice(['2nd', '3rd', '5th', '10th', '21st'])} floor",
 lambda: f"a growth of {n(1, 60)}%",
 lambda: f"we have {n(5, 40)} employees",
 lambda: f"call me after {R.randint(1, 11)} am",
 lambda: f"last week I bought {n(2, 9)} kg of apples",
 lambda: f"please come tomorrow",
 lambda: f"thanks for your help",
 lambda: f"this is really good",
 lambda: f"we waited for {n(5, 50)} minutes",
 lambda: f"in the 21st century",
 lambda: f"the budget is ${n(2, 90)} million",
],
}
LANGS = list(T)
SEPS = [", ", ", ", " — ", ": ", ". ", ". ", "! ", "? "]

def clause(lang, first):
    c = R.choice(T[lang])()
    return c[0].upper() + c[1:] if first else c

def line():
    k = R.choice([2, 2, 2, 3, 3, 4])
    ls = [R.choice(LANGS)]
    while len(ls) < k:
        l = R.choice(LANGS)
        if l != ls[-1]:
            ls.append(l)
    out = []
    first = True
    for i, l in enumerate(ls):
        c = clause(l, first)
        if i == k - 1:
            c += "" if c.endswith(".") else R.choice([".", ".", "!", "?"])
            out += [l, c]
        else:
            s = R.choice(SEPS)
            if c.endswith(".") and s.strip() == ".":
                s = " "
            out += [l, c, s]
            first = s.strip() in ".!?"
    return "\t".join(out)

def main():
    nl, seed = int(sys.argv[1]), int(sys.argv[2])
    R.seed(seed)
    for _ in range(nl):
        print(line())

main()
