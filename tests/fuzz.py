"""Random junk and edge-case strings for tests/fuzz.pl: python3 tests/fuzz.py N SEED"""
import random, sys
R = random.Random(int(sys.argv[2]))
POOL = list("абвгґдеєжзиіїйклмнопрстуфхцчшщьюяыэъё АБВІЇЄЫЭ abcdefghijklmnopqrstuvwxyz ABCXYZIVLM ąęłńśźżćó ğışçöüİ 0123456789 .,;:!?-–—()[]\"'’/%$€£₴₽°²³#@&*+=<>№ \t")
WORDS = ["5", "14:30", "2024", "1,5", "3.14", "XXI", "km", "кг", "zł", "TL", "$", "€100", "+48", "15.03.2024", "10'da", "п'ять",
         "NATO", "iPhone", "e-mail", "COVID-19", "IPv6", "5G", "т.е.", "np.", "Dr", "ул.", "№5", "1/2", "-5°C", "50%", "3:1",
         "www.example.com", "a@b.pl", "😀", "́", "<b>", "&amp;", "...", "!!!", "——", "1990s", "21st", "5-го", "3-ci", "lata 90.",
         "Привіт", "Hello", "Cześć", "Merhaba", "Привет", "und", "der"]
def junk():
    k = R.randint(0, 60)
    return "".join(R.choice(POOL) for _ in range(k))
def words():
    return " ".join(R.choice(WORDS) for _ in range(R.randint(1, 12)))
n = int(sys.argv[1])
for i in range(n):
    s = junk() if i % 2 else words()
    print(s.replace("\n", " "))
