"""Random written English sentences in the ITN's canonical style, for the
round trip ITN(TN(x)) == x.  python3 tests/corpus_gen.py N SEED > corpus.txt"""
import random, sys

MONTHS = "January February March April May June July August September October November December".split()
UNITS = ["km", "kg", "mph", "GB", "MB", "lb", "mi", "ft", "°F", "°C", "kWh", "ml"]
NOUNS = ["people", "years", "days", "students", "games", "cars", "votes", "items", "pages"]
STARTS = ["Today", "Overall", "Reportedly", "In total", "Yesterday", "Here", "Also", "Officially"]
ENDS = ["was reported.", "happened.", "was expected.", "passed.", "was confirmed.", "was noted."]

def num(n):
    return f"{n:,}" if n >= 10000 else str(n)

def suffix(n):
    if 11 <= n % 100 <= 13: return "th"
    return {1: "st", 2: "nd", 3: "rd"}.get(n % 10, "th")

def item():
    k = random.randrange(16)
    r = random.random
    if k == 0: return f"{num(random.randint(10, 999999))} {random.choice(NOUNS)}"
    if k == 1:
        u = random.choice(UNITS); n = random.randint(10, 999)
        return f"{n}{u}" if u.startswith("°") else f"{n} {u}"
    if k == 2: return f"${random.randint(2, 9999)}" if r() < 0.5 else f"${random.randint(2, 999)}.{random.randint(10, 99)}"
    if k == 3: return f"€{random.randint(2, 9999)}"
    if k == 4: return f"{random.randint(10, 99)}%" if r() < 0.6 else f"{random.randint(1, 99)}.{random.randint(1, 9)}%"
    if k == 5: return f"{random.choice(MONTHS)} {random.randint(1, 28)}, {random.randint(1950, 2030)}"
    if k == 6: return f"{random.randint(1, 28)} {random.choice(MONTHS)} {random.randint(1950, 2030)}"
    if k == 7: return f"in {random.randint(1950, 2030)}"
    if k == 8: return f"the {random.randint(195, 202)}0s"
    if k == 9:
        n = random.randint(10, 99); return f"{n}{suffix(n)}"
    if k == 10:
        h = random.randint(1, 12); m = random.choice([10, 15, 20, 30, 45, 59])
        return f"at {h}:{m} {random.choice(['a.m.', 'p.m.'])}"
    if k == 11: return f"({random.randint(200, 999)}) {random.randint(200, 999)}-{random.randint(1000, 9999)}"
    if k == 12: return f"{random.choice(['info', 'john', 'sales'])}@{random.choice(['example', 'acme', 'mail'])}.com"
    if k == 13:
        a, b = random.randint(10, 50), random.randint(10, 50); return f"{a} + {b} = {a + b}"
    if k == 14: return f"{random.randint(2, 9)} million dollars".replace(" dollars", "").join(["$", ""])
    return random.choice(["FBI", "NASA", "CIA", "BBC", "NATO", "USB"])

def main():
    n, seed = int(sys.argv[1]), int(sys.argv[2])
    random.seed(seed)
    for _ in range(n):
        print(f"{random.choice(STARTS)} {item()} {random.choice(ENDS)}")

main()
