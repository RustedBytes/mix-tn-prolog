"""Smoke test for the Python bindings: python3 python_smoke.py"""
import tr_tn_prolog as tn

n = tn.Normalizer()
assert n.normalize("2024'te 5 kg aldım.") == "iki bin yirmi dörtte beş kilogram aldım."
assert n.normalize("5-6 kişi", range_style="ile") == "beş ile altı kişi"
assert n.normalize("THY", letters="tdk") == "te he ye"
assert n.denormalize("saat on dört otuzda") == "saat 14:30'da"
assert n.denormalize_asr("dokuza çeyrek var") == "8:45"
assert n.denormalize_asr("ııı beş kişi", drop_fillers=True) == "5 kişi"
assert n.normalize("Huawei'den", vocabulary={"Huawei": "vavey"}) == "vaveyden"
assert n.normalize("Google'da", foreign_words=False) == "Google'da"
assert n.denormalize("yüz dolar", currency_symbols=True) == "$100"
assert n.denormalize_asr("uskudar saat kaçta", punctuate=True, asr_vocabulary=["Üsküdar"]) == "Üsküdar saat kaçta?"
f = n.flag_uncertain("Sayfa 5. Sonra")
assert f[0]["category"] == "ordinal_or_sentence_end" and (f[0]["start"], f[0]["stop"]) == (6, 8), f
print(n.tokenize("Ankara'da 5 kg."))
print(n.split_sentences("Dr. Ali geldi. Nasılsın?"))
try:
    n.normalize("x", range_style="bad")
except ValueError as e:
    print("ValueError:", e)
p = tn.Pool(2)
outs = p.normalize_batch(["5 kg", "%50'ye"])
assert outs == ["beş kilogram", "yüzde elliye"], outs
assert p.denormalize_batch(outs) == ["5 kg", "%50'ye"]
assert p.denormalize_asr_batch(["iki buçuk milyon lira"]) == ["2,5 milyon TL"]
assert p.denormalize_asr_batch(["geliyor musun"], punctuate=True) == ["Geliyor musun?"]
try:
    s = tn.Normalizer(engine="swi")
    assert s.normalize("5 kg") == "beş kilogram"
    print("swi engine: ok")
except ValueError as e:
    print("(no swi engine in this build)", e)
print("ok")
