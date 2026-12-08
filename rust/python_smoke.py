"""Smoke test for the Python bindings: python3 python_smoke.py"""
import mix_tn_prolog as mix

n = mix.Normalizer()
assert n.normalize("Mam spotkanie o 15:00, потом поеду домой.") == "Mam spotkanie o piętnastej, потом поеду домой."
assert n.normalize("I paid 100 złotych za bilet.") == "I paid sto złotych za bilet."
assert n.denormalize("mam spotkanie o piętnastej потом поеду домой") == "mam spotkanie o 15:00 потом поеду домой"
assert n.denormalize_asr("um can you call me at half past three а потом в семь вечера", drop_fillers=True, punctuate=True) \
    == "Can you call me at 3:30 а потом в 7 вечера?"
s = n.segments("Привіт, how are you?")
assert [x["language"] for x in s] == ["uk", "en"], s
f = n.flag_uncertain("Это 05.06.2024.")
assert f[0]["category"] == "date_order", f
print(n.tokenize("Ціна 5 zł."))
print(n.split_sentences("Привіт. Hello! Cześć?"))
r = mix.Normalizer(languages=["ru"])
assert r.normalize("5-7 кг.", ru={"range_style": "from_to"}) == "от пяти до семи килограммов."
h = mix.Normalizer(foreign_words="host")
assert len(h.segments("Купил iPhone вчера.")) == 1
try:
    n.normalize("x", ru={"range_style": "Bad Value"})
except ValueError as e:
    print("ValueError:", e)
p = mix.Pool(2)
outs = p.normalize_batch(["Привіт, how are you?", "Toplantı saat 10'da, then lunch."])
assert outs == ["Привіт, how are you?", "Toplantı saat onda, then lunch."], outs
assert p.denormalize_batch(outs) == ["Привіт, how are you?", "Toplantı saat 10'da, then lunch."]
try:
    s = mix.Normalizer(engine="swi")
    assert s.normalize("Mam spotkanie o 15:00, потом поеду домой.") == "Mam spotkanie o piętnastej, потом поеду домой."
    print("swi engine: ok")
except ValueError as e:
    print("(no swi engine in this build)", e)
print("ok")
