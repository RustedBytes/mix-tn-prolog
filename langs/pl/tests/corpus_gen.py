"""Random written Polish sentences in the ITN's canonical style, for the
round trip ITN(TN(x)) == x.  python3 tests/corpus_gen.py N SEED > corpus.txt"""
import random, sys

MONTHS = "stycznia lutego marca kwietnia maja czerwca lipca sierpnia września października listopada grudnia".split()
UNITS = ["km", "m", "cm", "mm", "kg", "g", "t", "l", "ml", "%", "ha", "MB", "GB", "kW"]
COUNTERS = ["osób", "dni", "lat", "razy", "sztuk", "stron", "uczestników", "domów", "mieszkańców", "studentów"]
PREPS = ["do", "około", "ponad", "bez", "przez", "dla", "według"]
WORDS = ["Dzisiaj", "Razem", "Łącznie", "W raporcie", "Według danych", "Mniej więcej", "Wczoraj", "Tutaj", "Także"]
TAILS = ["było.", "podano.", "odnotowano.", "oczekuje się.", "minęło.", "wzrosło.", "spadło."]

def num(n):
    return f"{n:,}".replace(",", " ") if n >= 10000 else str(n)

def roman(n):
    out = ""
    for v, s in [(1000, "M"), (900, "CM"), (500, "D"), (400, "CD"), (100, "C"), (90, "XC"), (50, "L"),
                 (40, "XL"), (10, "X"), (9, "IX"), (5, "V"), (4, "IV"), (1, "I")]:
        while n >= v:
            out += s; n -= v
    return out

def item():
    k = random.randrange(17)
    r = random.random
    if k == 0:
        n = random.choice([random.randint(10, 99), random.randint(100, 9999), random.randint(10000, 999999)])
        return f"{num(n)} {random.choice(COUNTERS)}" if n % 10 >= 5 or n % 10 <= 1 or 12 <= n % 100 <= 14 else f"{num(n)}"
    if k == 1:
        return f"{random.choice(PREPS)} {random.randint(10, 999)} {random.choice(UNITS)}".replace(" %", "%")
    if k == 2:
        n = random.randint(10, 99999)
        return f"{num(n)} zł" if r() < 0.6 else f"{num(n)},{random.randint(10, 99)} zł"
    if k == 3:
        return f"${random.randint(10, 9999)}" if r() < 0.5 else f"€{random.randint(10, 9999)}"
    if k == 4:
        return f"{random.randint(1, 28)} {random.choice(MONTHS)} {random.randint(1900, 2030)} roku"
    if k == 5:
        return f"w {random.randint(1950, 2030)} roku"
    if k == 6:
        h, m = random.randint(1, 23), random.choice([10, 15, 20, 30, 45, 59])
        return f"o {h}:{m}"
    if k == 7:
        return f"w {roman(random.randint(11, 21))} wieku"
    if k == 8:
        return f"na {random.randint(1, 30)}. piętrze"
    if k == 9:
        return f"+48 {random.randint(500, 899)} {random.randint(100, 999)} {random.randint(100, 999)}"
    if k == 10:
        return f"{random.randint(1, 9)},{random.randint(1, 9)} {random.choice(['km', 'kg', 'l', '%'])}".replace(" %", "%")
    if k == 11:
        b = random.randint(3, 9); a = random.randint(1, b - 1)
        return f"{a}/{b}"
    if k == 12:
        return random.choice(["PKP", "PKO", "NFZ", "ONZ", "ZUS", "NATO", "UE"])
    if k == 13:
        return f"{random.randint(2, 9)} {random.choice(['mln', 'mld'])} zł"
    if k == 14:
        return f"wynik {random.randint(0, 9)}:{random.randint(0, 9)}"
    if k == 15:
        return f"od {random.randint(5, 11)}:00 do {random.randint(14, 22)}:00"
    return f"{random.randint(10, 60)}%"

def main():
    n, seed = int(sys.argv[1]), int(sys.argv[2])
    random.seed(seed)
    for _ in range(n):
        print(f"{random.choice(WORDS)} {item()} {random.choice(TAILS)}")

main()
