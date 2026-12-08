"""Smoke test for the Python bindings: python3 python_smoke.py"""
import ru_tn_prolog as tn

n = tn.Normalizer()
assert n.normalize("Расстояние до 5 км.") == "Расстояние до пяти километров."
assert n.normalize("5-7 кг.", range_style="from_to") == "от пяти до семи килограммов."
assert n.normalize("В 2024 году", yo=False) == "В две тысячи двадцать четвертом году"
assert n.normalize("Huawei", vocabulary={"Huawei": "хуавей"}) == "хуавей"
assert n.denormalize("в две тысячи двадцать четвёртом году") == "в 2024 году"
assert n.denormalize_asr("в половине третьего") == "в 2:30"
assert n.denormalize_asr("сколько стоит", punctuate=True) == "Сколько стоит?"
assert n.denormalize_asr("я живу на тверской", asr_vocabulary=["Тверской"]) == "я живу на Тверской"
f = n.flag_uncertain("в 5 км")
assert f[0]["category"] == "case_by_preposition", f
print(n.tokenize("Цена 5 руб."))
print(n.split_sentences("Т.е. так. Да?"))
try:
    n.normalize("x", range_style="bad")
except ValueError as e:
    print("ValueError:", e)
p = tn.Pool(2)
outs = p.normalize_batch(["до 5 км", "на 10%"])
assert outs == ["до пяти километров", "на десять процентов"], outs
assert p.denormalize_batch(outs) == ["до 5 км", "на 10%"]
assert p.denormalize_asr_batch(["полтора часа"]) == ["1,5 часа"]
try:
    s = tn.Normalizer(engine="swi")
    assert s.normalize("5 кг") == "пять килограммов"
    print("swi engine: ok")
except ValueError as e:
    print("(no swi engine in this build)", e)
print("ok")
