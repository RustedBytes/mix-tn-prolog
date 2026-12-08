"""Random written Turkish sentences in the ITN's canonical style, for the
round trip ITN(TN(x)) == x.  python3 tests/corpus_gen.py N SEED > corpus.txt"""
import random, sys

MONTHS = "Ocak Şubat Mart Nisan Mayıs Haziran Temmuz Ağustos Eylül Ekim Kasım Aralık".split()
UNITS = ["km", "m", "cm", "mm", "kg", "g", "mg", "l", "ml", "m²", "m³", "ha", "kW", "MB", "GB", "kcal"]
COUNTERS = ["kişi", "gün", "yıl", "kez", "tane", "adet", "öğrenci", "sayfa", "ev", "araç"]
WORDS = ["Bugün", "Toplam", "Sonuçta", "Raporda", "Haberde", "Yaklaşık", "Dün", "Burada", "Ayrıca"]
TAILS = ["oldu.", "açıklandı.", "kaydedildi.", "bekleniyor.", "geçti.", "arttı.", "azaldı."]
VOWEL = {}

def last_vowel(w):
    for c in reversed(w):
        if c in "aeıioöuü":
            return c
    return "e"

def loc(word):
    """Locative suffix written after a number read as `word`."""
    v = last_vowel(word)
    d = "t" if word[-1] in "fstkçşhp" else "d"
    return d + ("a" if v in "aıou" else "e")

ONES = ["", "bir", "iki", "üç", "dört", "beş", "altı", "yedi", "sekiz", "dokuz"]
TENS = ["", "on", "yirmi", "otuz", "kırk", "elli", "altmış", "yetmiş", "seksen", "doksan"]

def spoken_last(n):
    if n == 0:
        return "sıfır"
    for s, w in [(10**9, "milyar"), (10**6, "milyon"), (1000, "bin"), (100, "yüz")]:
        if n % s == 0 and n >= s:
            return w
    if n % 10:
        return ONES[n % 10]
    return TENS[(n % 100) // 10]

def num(n):
    s = str(n)
    if n >= 10000:
        s = f"{n:,}".replace(",", ".")
    return s

def r():
    return random.random()

def item():
    k = random.randrange(19)
    if k == 14:
        return f"{random.choice(['info', 'destek', 'ali'])}@{random.choice(['ornek', 'firma', 'okul'])}.com{random.choice(['', '.tr'])}"
    if k == 15:
        return f"www.{random.choice(['haber', 'site', 'magaza'])}.com.tr"
    if k == 16:
        return f"{random.choice(MONTHS)} {random.randint(1950, 2030)}"
    if k == 17:
        return f"-{random.randint(1, 40)}°"
    if k == 18:
        return f"{random.randint(1, 9)}. {random.choice(['kat', 'sınıf', 'madde', 'bölüm', 'etap'])}"
    if k == 0:
        n = random.choice([random.randint(10, 99), random.randint(100, 9999), random.randint(10000, 9999999)])
        c = random.choice(COUNTERS)
        return f"{num(n)} {c}"
    if k == 1:
        n = random.randint(2, 999)
        return f"{num(n)} {random.choice(UNITS)}"
    if k == 2:
        n = random.randint(1, 99999)
        if r() < 0.5:
            return f"{num(n)} TL"
        return f"{num(n)},{random.randint(10, 99)} TL"
    if k == 3:
        n = random.randint(1, 100)
        if r() < 0.3:
            return f"%{n},{random.randint(1, 9)}"
        return f"%{n}"
    if k == 4:
        return f"{random.randint(1, 28)} {random.choice(MONTHS)} {random.randint(1900, 2030)}"
    if k == 5:
        h, m = random.randint(0, 23), random.choice([0, 5, 10, 15, 30, 45, 59])
        return f"saat {h}:{m:02d}" if m else f"saat {h}"
    if k == 6:
        n = random.randint(10, 120)
        return f"{n}. {random.choice(['yüzyıl', 'sırada', 'kat', 'madde', 'yıl'])}"
    if k == 7:
        n = random.randint(1000, 2100)
        return f"{n}'{loc(spoken_last(n))}"
    if k == 8:
        a = random.randint(2, 50); b = random.randint(2, 50)
        return f"{a} + {b} = {a + b}"
    if k == 9:
        b = random.randint(3, 12); a = random.randint(1, b - 1)
        return f"{a}/{b}"
    if k == 10:
        a = random.randint(2, 20)
        return f"{a}-{a + random.randint(1, 5)} {random.choice(COUNTERS)}"
    if k == 11:
        return random.choice(["TBMM", "THY", "TRT", "ABD", "PTT", "SGK", "NATO", "TÜBİTAK", "ODTÜ"])
    if k == 12:
        return f"0{random.choice(['532', '505', '212', '216'])} {random.randint(100, 999)} {random.randint(10, 99)} {random.randint(10, 99)}"
    n = random.randint(2, 4) * random.choice([10**6, 10**9])
    s = f"{n // (10**6 if n < 10**9 else 10**9)} {'milyon' if n < 10**9 else 'milyar'}"
    return s + random.choice([" TL", " kişi", ""])

def main():
    n, seed = int(sys.argv[1]), int(sys.argv[2])
    random.seed(seed)
    for _ in range(n):
        print(f"{random.choice(WORDS)} {item()} {random.choice(TAILS)}")

main()
