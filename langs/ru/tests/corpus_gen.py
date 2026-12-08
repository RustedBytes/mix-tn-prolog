"""Random written Russian sentences in the ITN's canonical style, for the
round trip ITN(TN(x)) == x.  python3 tests/corpus_gen.py N SEED > corpus.txt"""
import random, sys

MONTHS = "января февраля марта апреля мая июня июля августа сентября октября ноября декабря".split()
UNITS = ["км", "м", "см", "мм", "кг", "г", "т", "л", "мл", "%", "га", "МБ", "ГБ", "кВт"]
COUNTERS = ["человек", "дней", "лет", "раз", "штук", "страниц", "участников", "домов"]
PREPS = ["до", "около", "более", "свыше", "без", "к", "при", "о", "на", "через"]
WORDS = ["Сегодня", "Всего", "Итого", "В отчёте", "По данным", "Примерно", "Вчера", "Здесь", "Также"]
TAILS = ["было.", "сообщили.", "зафиксировано.", "ожидается.", "прошло.", "выросло.", "снизилось."]

def num(n):
    s = str(n)
    return f"{n:,}".replace(",", " ") if n >= 10000 else s

def roman(n):
    out = ""
    for v, s in [(1000, "M"), (900, "CM"), (500, "D"), (400, "CD"), (100, "C"), (90, "XC"), (50, "L"),
                 (40, "XL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")]:
        while n >= v:
            out += s; n -= v
    return out

def item():
    k = random.randrange(15)
    r = random.random
    if k == 0:
        n = random.choice([random.randint(10, 99), random.randint(100, 9999), random.randint(10000, 999999)])
        return f"{num(n)} {random.choice(['человек', 'участников', 'жителей', 'книг'])}" if n % 10 >= 5 or n % 10 == 0 or 11 <= n % 100 <= 14 else f"{num(n)}"
    if k == 1:
        return f"{random.choice(PREPS)} {random.randint(10, 999)} {random.choice(UNITS)}".replace(" %", "%")
    if k == 2:
        n = random.randint(10, 99999)
        return f"{num(n)} руб." if r() < 0.6 else f"{num(n)},{random.randint(10, 99)} руб."
    if k == 3:
        return f"${random.randint(10, 9999)}" if r() < 0.5 else f"€{random.randint(10, 9999)}"
    if k == 4:
        return f"{random.randint(1, 28)} {random.choice(MONTHS)} {random.randint(1900, 2030)} года"
    if k == 5:
        return f"в {random.randint(1950, 2030)} году"
    if k == 6:
        h, m = random.randint(0, 23), random.choice([10, 15, 20, 30, 45, 59])
        return f"в {h}:{m}"
    if k == 7:
        return f"{roman(random.randint(11, 21))} век"
    if k == 8:
        return f"на {random.randint(10, 30)}-м этаже"
    if k == 9:
        return f"+7 {random.randint(900, 999)} {random.randint(100, 999)}-{random.randint(10, 99)}-{random.randint(10, 99)}"
    if k == 10:
        return f"{random.randint(1, 9)},{random.randint(1, 9)} {random.choice(['км', 'кг', 'л', '%'])}".replace(" %", "%")
    if k == 11:
        b = random.randint(3, 9); a = random.randint(2, b - 1)
        return f"{a}/{b}"
    if k == 12:
        return random.choice(["ФСБ", "МГУ", "СНГ", "ООН", "НАТО", "РФ", "МВД"])
    if k == 13:
        return f"{random.randint(2, 9)} {random.choice(['млн', 'млрд'])} руб."
    return f"{random.randint(10, 60)}%"

def main():
    n, seed = int(sys.argv[1]), int(sys.argv[2])
    random.seed(seed)
    for _ in range(n):
        print(f"{random.choice(WORDS)} {item()} {random.choice(TAILS)}")

main()
