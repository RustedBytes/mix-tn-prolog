"""Smoke test for the Python bindings: python3 python_smoke.py"""
import pl_tn_prolog as tn

n = tn.Normalizer()
assert n.normalize("Zostało do 5 km.") == "Zostało do pięciu kilometrów."
assert n.normalize("5-7 kg.", range_style="compact") == "pięć-siedem kilogramów."
assert n.normalize("15 marca", date_case="nom") == "piętnasty marca"
assert n.normalize("Huawei", vocabulary={"Huawei": "hułej"}) == "hułej"
assert n.denormalize("w dwa tysiące dwudziestym czwartym roku") == "w 2024 roku"
assert n.denormalize_asr("wpół do trzeciej") == "2:30"
assert n.denormalize_asr("ile to kosztuje", punctuate=True) == "Ile to kosztuje?"
assert n.denormalize_asr("jadę do warszawy", asr_vocabulary=["Warszawa"]) == "jadę do Warszawy"
f = n.flag_uncertain("w 5 km")
assert f[0]["category"] == "case_by_preposition", f
print(n.tokenize("Cena 5 zł."))
print(n.split_sentences("Np. tak. Dobrze?"))
try:
    n.normalize("x", range_style="bad")
except ValueError as e:
    print("ValueError:", e)
p = tn.Pool(2)
outs = p.normalize_batch(["do 5 km", "o 10%"])
assert outs == ["do pięciu kilometrów", "o dziesięć procent"], outs
assert p.denormalize_batch(outs) == ["do 5 km", "o 10%"]
assert p.denormalize_asr_batch(["półtorej godziny"]) == ["1,5 godziny"]
try:
    s = tn.Normalizer(engine="swi")
    assert s.normalize("5 kg") == "pięć kilogramów"
    print("swi engine: ok")
except ValueError as e:
    print("(no swi engine in this build)", e)
print("ok")
