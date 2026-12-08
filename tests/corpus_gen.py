"""Code-switched written text for the round trip ITN(TN(x)) == x: sentences
from every language's own generator (each in its ITN's canonical style, the
ones its own library round-trips, ending in . ! or ?), put
together two or three at a time in different languages, and some joined
inside one sentence with a comma.
    python3 tests/corpus_gen.py N SEED > corpus.txt"""
import random, subprocess, sys, os

HERE = os.path.dirname(os.path.abspath(__file__))
LANGS = ["uk", "ru", "tr", "en", "pl"]

def run(args, lines, cwd):
    p = subprocess.run(args, input="\n".join(lines) + "\n", capture_output=True, text=True, cwd=cwd)
    return p.stdout.splitlines()

def lines(lang, n, seed):
    """n sentences of the language's own generator that its own library
    round-trips exactly (so a failure here is the mixing's)."""
    d = os.path.join(HERE, "..", "langs", lang)
    gen = os.path.join(d, "tests", "corpus_gen.py")
    out = subprocess.run([sys.executable, gen, str(3 * n), str(seed)], capture_output=True, text=True, check=True).stdout
    ls = [l for l in out.splitlines() if l.strip()]
    if lang == "uk":
        sp = run(["swipl", "tests/batch_tn.pl"], ls, d)
        back = run(["swipl", "tests/batch_itn.pl"], sp, d)
    else:
        sp = run(["swipl", "tests/batch.pl", "tn"], ls, d)
        back = run(["swipl", "tests/batch.pl", "itn"], sp, d)
    ok = [a for a, b in zip(ls, back) if a == b and a.rstrip()[-1:] in ".!?"]
    return ok[:n] or ls[:n]

def main():
    n, seed = int(sys.argv[1]), int(sys.argv[2])
    random.seed(seed)
    pools = {l: lines(l, n, seed) for l in LANGS}
    for _ in range(n):
        k = random.choice([2, 2, 3])
        ls = random.sample(LANGS, k)
        parts = [random.choice(pools[l]) for l in ls]
        if k == 2 and random.random() < 0.3 and parts[0].endswith("."):
            second = parts[1]
            print(parts[0][:-1] + ", " + second[0].lower() + second[1:])
        else:
            print(" ".join(parts))

main()
