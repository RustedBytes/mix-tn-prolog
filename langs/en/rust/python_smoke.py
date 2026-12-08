"""Smoke test for the Python bindings: python3 python_smoke.py"""
import en_tn_prolog as tn

n = tn.Normalizer()
assert n.normalize("I paid $1.50 in 1990.") == "I paid one dollar and fifty cents in nineteen ninety."
assert n.normalize("105", and_style="uk") == "one hundred and five"
assert n.normalize("Huawei", vocabulary={"Huawei": "wah way"}) == "wah way"
assert n.denormalize("on march fifteenth twenty twenty four") == "on March 15, 2024"
assert n.denormalize_asr("quarter to five") == "4:45"
assert n.denormalize_asr("what time is it", punctuate=True) == "What time is it?"
assert n.denormalize_asr("i work at microsft", asr_vocabulary=["Microsoft"]) == "i work at Microsoft"
f = n.flag_uncertain("Due 03/04/2024")
assert f[0]["category"] == "date_order", f
print(n.tokenize("It's $5."))
print(n.split_sentences("Dr. Smith came. He left!"))
try:
    n.normalize("x", and_style="bad")
except ValueError as e:
    print("ValueError:", e)
p = tn.Pool(2)
outs = p.normalize_batch(["$25", "50%"])
assert outs == ["twenty five dollars", "fifty percent"], outs
assert p.denormalize_batch(outs) == ["$25", "50%"]
assert p.denormalize_asr_batch(["half past three"]) == ["3:30"]
try:
    s = tn.Normalizer(engine="swi")
    assert s.normalize("5 kg") == "five kilograms"
    print("swi engine: ok")
except ValueError as e:
    print("(no swi engine in this build)", e)
print("ok")
