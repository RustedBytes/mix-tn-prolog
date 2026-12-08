%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(tr_lexicon, [ tr_unit/3, tr_per/2, tr_currency/4, tr_abbreviation/2, tr_letter_name/3,
                        tr_word_acronym/2, tr_known_acronym/1, tr_month/2, tr_counter/1, tr_counter_f/2,
                        tr_filler/1, tr_symbol_word/2, tr_ordinal_noun/1, tr_foreign/2 ]).
:- use_module(tr_chars).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  Turkish lexicons. Nouns stay singular after numbers ("beş kilogram").

    tr_unit(Written, Spoken, Kind)
*/

tr_unit("km", "kilometre", length).
tr_unit("m", "metre", length).
tr_unit("cm", "santimetre", length).
tr_unit("mm", "milimetre", length).
tr_unit("µm", "mikrometre", length).
tr_unit("μm", "mikrometre", length).
tr_unit("nm", "nanometre", length).
tr_unit("mil", "mil", length).
tr_unit("km²", "kilometrekare", area).
tr_unit("km2", "kilometrekare", area).
tr_unit("m²", "metrekare", area).
tr_unit("m2", "metrekare", area).
tr_unit("cm²", "santimetrekare", area).
tr_unit("cm2", "santimetrekare", area).
tr_unit("mm²", "milimetrekare", area).
tr_unit("ha", "hektar", area).
tr_unit("dönüm", "dönüm", area).
tr_unit("m³", "metreküp", volume).
tr_unit("m3", "metreküp", volume).
tr_unit("cm³", "santimetreküp", volume).
tr_unit("cm3", "santimetreküp", volume).
tr_unit("kg", "kilogram", mass).
tr_unit("g", "gram", mass).
tr_unit("gr", "gram", mass).
tr_unit("mg", "miligram", mass).
tr_unit("µg", "mikrogram", mass).
tr_unit("mcg", "mikrogram", mass).
tr_unit("ton", "ton", mass).
tr_unit("l", "litre", volume).
tr_unit("lt", "litre", volume).
tr_unit("L", "litre", volume).
tr_unit("ml", "mililitre", volume).
tr_unit("mL", "mililitre", volume).
tr_unit("cl", "santilitre", volume).
tr_unit("dl", "desilitre", volume).
tr_unit("°C", "derece", temp).
tr_unit("℃", "derece", temp).
tr_unit("°F", "derece Fahrenhayt", temp).
tr_unit("°", "derece", temp).
tr_unit("K", "kelvin", temp).
tr_unit("sn", "saniye", time).
tr_unit("s", "saniye", time).
tr_unit("ms", "milisaniye", time).
tr_unit("dk", "dakika", time).
tr_unit("sa", "saat", time).
tr_unit("KB", "kilobayt", data).
tr_unit("MB", "megabayt", data).
tr_unit("GB", "gigabayt", data).
tr_unit("TB", "terabayt", data).
tr_unit("kB", "kilobayt", data).
tr_unit("Mbps", "megabit", rate).
tr_unit("Gbps", "gigabit", rate).
tr_unit("kbps", "kilobit", rate).
tr_unit("W", "vat", power).
tr_unit("kW", "kilovat", power).
tr_unit("MW", "megavat", power).
tr_unit("GW", "gigavat", power).
tr_unit("kWh", "kilovatsaat", energy).
tr_unit("kWs", "kilovatsaat", energy).
tr_unit("MWh", "megavatsaat", energy).
tr_unit("V", "volt", electric).
tr_unit("kV", "kilovolt", electric).
tr_unit("A", "amper", electric).
tr_unit("mA", "miliamper", electric).
tr_unit("mAh", "miliamper saat", electric).
tr_unit("Hz", "hertz", frequency).
tr_unit("kHz", "kilohertz", frequency).
tr_unit("MHz", "megahertz", frequency).
tr_unit("GHz", "gigahertz", frequency).
tr_unit("dB", "desibel", sound).
tr_unit("kcal", "kilokalori", energy).
tr_unit("cal", "kalori", energy).
tr_unit("HP", "beygir gücü", power).
tr_unit("hp", "beygir gücü", power).
tr_unit("bar", "bar", pressure).
tr_unit("atm", "atmosfer", pressure).
tr_unit("inç", "inç", length).
tr_unit("ft", "fit", length).
tr_unit("mi", "mil", length).
tr_unit("oz", "ons", mass).
tr_unit("lb", "libre", mass).
tr_unit("kPa", "kilopaskal", pressure).
tr_unit("Pa", "paskal", pressure).
tr_unit("hPa", "hektopaskal", pressure).
tr_unit("mbar", "milibar", pressure).
tr_unit("mmHg", "milimetre cıva", pressure).
tr_unit("kJ", "kilojul", energy).
tr_unit("MJ", "megajul", energy).
tr_unit("Wh", "vatsaat", energy).
tr_unit("Ah", "amper saat", electric).
tr_unit("µs", "mikrosaniye", time).
tr_unit("ns", "nanosaniye", time).
tr_unit("Mb", "megabit", data).
tr_unit("Gb", "gigabit", data).
tr_unit("PB", "petabayt", data).
tr_unit("ppm", "pe pe me", ratio).
tr_unit("cc", "se se", volume).
tr_unit("µl", "mikrolitre", volume).
tr_unit("dk.", "dakika", time).

%  "100 km/sa" -> "saatte yüz kilometre": rate units read with the
%  denominator first, in the locative.
tr_per("sa", "saatte").
tr_per("saat", "saatte").
tr_per("h", "saatte").
tr_per("sn", "saniyede").
tr_per("s", "saniyede").
tr_per("dk", "dakikada").

%  tr_currency(Written, Spoken, SubunitSpoken, Kind): Kind = symbol | code
tr_currency("₺", "lira", "kuruş", symbol).
tr_currency("TL", "lira", "kuruş", code).
tr_currency("TRY", "lira", "kuruş", code).
tr_currency("$", "dolar", "sent", symbol).
tr_currency("USD", "dolar", "sent", code).
tr_currency("€", "avro", "sent", symbol).
tr_currency("EUR", "avro", "sent", code).
tr_currency("£", "sterlin", "peni", symbol).
tr_currency("GBP", "sterlin", "peni", code).
tr_currency("¥", "yen", "", symbol).
tr_currency("JPY", "yen", "", code).
tr_currency("CHF", "İsviçre frangı", "", code).
tr_currency("₽", "ruble", "", symbol).
tr_currency("RUB", "ruble", "", code).
tr_currency("₼", "manat", "", symbol).
tr_currency("AZN", "manat", "", code).
tr_currency("BTC", "bitcoin", "", code).
tr_currency("₿", "bitcoin", "", symbol).
tr_currency("ETH", "ether", "", code).
tr_currency("AED", "dirhem", "", code).
tr_currency("SAR", "riyal", "", code).
tr_currency("CNY", "yuan", "", code).
tr_currency("INR", "rupi", "", code).
tr_currency("₹", "rupi", "", symbol).
tr_currency("KRW", "won", "", code).
tr_currency("₩", "won", "", symbol).
tr_currency("SEK", "İsveç kronu", "", code).
tr_currency("NOK", "Norveç kronu", "", code).
tr_currency("DKK", "Danimarka kronu", "", code).
tr_currency("CAD", "Kanada doları", "sent", code).
tr_currency("AUD", "Avustralya doları", "sent", code).
tr_currency("GEL", "lari", "", code).
tr_currency("UAH", "grivna", "", code).
tr_currency("₴", "grivna", "", symbol).
tr_currency("krş", "kuruş", "", code).

%  tr_abbreviation(Written, Spoken)
tr_abbreviation("Dr.", "doktor").
tr_abbreviation("Prof.", "profesör").
tr_abbreviation("Doç.", "doçent").
tr_abbreviation("Yrd.", "yardımcı").
tr_abbreviation("Öğr.", "öğretim").
tr_abbreviation("Gör.", "görevlisi").
tr_abbreviation("Av.", "avukat").
tr_abbreviation("Op.", "operatör").
tr_abbreviation("Uzm.", "uzman").
tr_abbreviation("Müh.", "mühendis").
tr_abbreviation("Sn.", "sayın").
tr_abbreviation("Hz.", "hazreti").
tr_abbreviation("Org.", "orgeneral").
tr_abbreviation("Korg.", "korgeneral").
tr_abbreviation("Alb.", "albay").
tr_abbreviation("Yzb.", "yüzbaşı").
tr_abbreviation("Bnb.", "binbaşı").
tr_abbreviation("vb.", "ve benzeri").
tr_abbreviation("vs.", "vesaire").
tr_abbreviation("vd.", "ve diğerleri").
tr_abbreviation("örn.", "örneğin").
tr_abbreviation("Örn.", "örneğin").
tr_abbreviation("bkz.", "bakınız").
tr_abbreviation("Bkz.", "bakınız").
tr_abbreviation("bk.", "bakınız").
tr_abbreviation("yy.", "yüzyıl").
tr_abbreviation("yak.", "yaklaşık").
tr_abbreviation("yakl.", "yaklaşık").
tr_abbreviation("çev.", "çeviren").
tr_abbreviation("haz.", "hazırlayan").
tr_abbreviation("sf.", "sayfa").
tr_abbreviation("s.", "sayfa").
tr_abbreviation("No.", "numara").
tr_abbreviation("no.", "numara").
tr_abbreviation("Nu.", "numara").
tr_abbreviation("Tel.", "telefon").
tr_abbreviation("tel.", "telefon").
tr_abbreviation("Cad.", "caddesi").
tr_abbreviation("Cd.", "caddesi").
tr_abbreviation("Sok.", "sokak").
tr_abbreviation("Sk.", "sokak").
tr_abbreviation("Mah.", "mahallesi").
tr_abbreviation("Mh.", "mahallesi").
tr_abbreviation("Apt.", "apartmanı").
tr_abbreviation("Blv.", "bulvarı").
tr_abbreviation("Bul.", "bulvarı").
tr_abbreviation("Üniv.", "üniversitesi").
tr_abbreviation("Fak.", "fakültesi").
tr_abbreviation("Böl.", "bölümü").
tr_abbreviation("Hst.", "hastanesi").
tr_abbreviation("Ltd.", "limited").
tr_abbreviation("Şti.", "şirketi").
tr_abbreviation("A.Ş.", "anonim şirketi").
tr_abbreviation("M.Ö.", "milattan önce").
tr_abbreviation("M.S.", "milattan sonra").
tr_abbreviation("MÖ", "milattan önce").
tr_abbreviation("T.C.", "Türkiye Cumhuriyeti").
tr_abbreviation("a.g.e.", "adı geçen eser").
tr_abbreviation("dk.", "dakika").
tr_abbreviation("Arş.", "araştırma").
tr_abbreviation("Dt.", "diş hekimi").
tr_abbreviation("Ecz.", "eczacı").
tr_abbreviation("Psk.", "psikolog").
tr_abbreviation("Kom.", "komiser").
tr_abbreviation("Ord.", "ordinaryüs").
tr_abbreviation("Bşk.", "başkan").
tr_abbreviation("Gn.", "genel").
tr_abbreviation("Gnl.", "genel").
tr_abbreviation("Md.", "müdür").
tr_abbreviation("Mdr.", "müdürü").
tr_abbreviation("Ör.", "örnek").
tr_abbreviation("ör.", "örnek").
tr_abbreviation("ç.n.", "çevirmenin notu").
tr_abbreviation("Ed.", "editör").
tr_abbreviation("Yay.", "yayınları").
tr_abbreviation("Tic.", "ticaret").
tr_abbreviation("San.", "sanayi").
tr_abbreviation("İnş.", "inşaat").
tr_abbreviation("Bl.", "blok").
tr_abbreviation("Tlf.", "telefon").
tr_abbreviation("İng.", "İngilizce").
tr_abbreviation("Alm.", "Almanca").
tr_abbreviation("Fr.", "Fransızca").
tr_abbreviation("Ar.", "Arapça").
tr_abbreviation("Far.", "Farsça").
tr_abbreviation("Lat.", "Latince").
tr_abbreviation("Yun.", "Yunanca").
tr_abbreviation("Pzt.", "pazartesi").
tr_abbreviation("Sal.", "salı").
tr_abbreviation("Çar.", "çarşamba").
tr_abbreviation("Per.", "perşembe").
tr_abbreviation("Cmt.", "cumartesi").
tr_abbreviation("Oca.", "ocak").
tr_abbreviation("Şub.", "şubat").
tr_abbreviation("Nis.", "nisan").
tr_abbreviation("Haz.", "haziran").
tr_abbreviation("Tem.", "temmuz").
tr_abbreviation("Ağu.", "ağustos").
tr_abbreviation("Eyl.", "eylül").
tr_abbreviation("Eki.", "ekim").
tr_abbreviation("Kas.", "kasım").
tr_abbreviation("Kur.", "kurucu").
tr_abbreviation("Gör.", "görevlisi").
tr_abbreviation("Hzl.", "hazırlayan").
tr_abbreviation("Koor.", "koordinatör").
tr_abbreviation("Vet.", "veteriner").
tr_abbreviation("Hem.", "hemşire").
tr_abbreviation("Mim.", "mimar").
tr_abbreviation("Kd.", "kıdemli").
tr_abbreviation("Ütğm.", "üsteğmen").
tr_abbreviation("Tğm.", "teğmen").
tr_abbreviation("sn.", "saniye").

%  Letter names in acronyms: tr_letter_name(Letter, Spoken, TdkSpoken).
%  K and H are read "ka" and "ha" in speech ("PKK", "THY"); TDK has "ke", "he".
tr_letter_name('A', "a", "a").
tr_letter_name('B', "be", "be").
tr_letter_name('C', "ce", "ce").
tr_letter_name('Ç', "çe", "çe").
tr_letter_name('D', "de", "de").
tr_letter_name('E', "e", "e").
tr_letter_name('F', "fe", "fe").
tr_letter_name('G', "ge", "ge").
tr_letter_name('Ğ', "yumuşak ge", "yumuşak ge").
tr_letter_name('H', "ha", "he").
tr_letter_name('I', "ı", "ı").
tr_letter_name('İ', "i", "i").
tr_letter_name('J', "je", "je").
tr_letter_name('K', "ka", "ke").
tr_letter_name('L', "le", "le").
tr_letter_name('M', "me", "me").
tr_letter_name('N', "ne", "ne").
tr_letter_name('O', "o", "o").
tr_letter_name('Ö', "ö", "ö").
tr_letter_name('P', "pe", "pe").
tr_letter_name('R', "re", "re").
tr_letter_name('S', "se", "se").
tr_letter_name('Ş', "şe", "şe").
tr_letter_name('T', "te", "te").
tr_letter_name('U', "u", "u").
tr_letter_name('Ü', "ü", "ü").
tr_letter_name('V', "ve", "ve").
tr_letter_name('Y', "ye", "ye").
tr_letter_name('Z', "ze", "ze").
tr_letter_name('Q', "kü", "kü").
tr_letter_name('W', "dabılyu", "çift ve").
tr_letter_name('X', "iks", "iks").

%  Acronyms read as words: tr_word_acronym(Acronym, Spoken).
tr_word_acronym(A, S) :- tr_word_acronym_(A, S0), !, S = S0.
tr_word_acronym_(A, S) :- memberchk(A-S, ["COVID"-"Kovid", "NASA"-"Nasa", "UNESCO"-"Unesco",
    "UNICEF"-"Unicef", "FIFA"-"Fifa", "UEFA"-"Uefa", "OPEC"-"Opek", "AIDS"-"Eyds", "NASDAQ"-"Nasdak",
    "LAN"-"Lan", "WAN"-"Van", "PIN"-"Pin", "ROM"-"Rom", "RAM"-"Ram", "LED"-"Led", "LASER"-"Lazer",
    "RADAR"-"Radar", "SONAR"-"Sonar", "NATO"-"Nato", "CERN"-"Sern", "ESA"-"Esa", "IKEA"-"İkea", "FIAT"-"Fiat", "GIF"-"Gif", "JPEG"-"Jipeg", "TEKNOFEST"-"Teknofest", "IBAN"-"İban", "ICAO"-"İkao", "IATA"-"İyata", "BIST"-"Bist", "WiFi"-"Vayfay"]).
tr_word_acronym_(A, S) :-
    memberchk(A, ["ASELSAN", "ROKETSAN", "HAVELSAN", "TÜBİTAK", "ODTÜ", "BOTAŞ", "TOKİ", "TÜİK",
    "TÜSİAD", "MÜSİAD", "TÜRKSAT", "TOGG", "AFAD", "İSKİ", "ASKİ", "TEDAŞ", "TEİAŞ", "TÜPRAŞ",
    "PETKİM", "YÖK", "KOSGEB", "TEMA", "DEAŞ", "İGDAŞ", "BEDAŞ", "AYEDAŞ", "TOBB", "TÜRMOB", "ASAL",
    "ÖTV", "KDV", "SİT"]),
    A = [F|R], tr_lower(R, RL), S = [F|RL].

%  Acronyms the ITN writes from letter names ("te be me me" -> "TBMM").
tr_known_acronym(W) :- memberchk(W, ["TBMM", "THY", "TRT", "ABD", "AB", "BM", "TDK", "TSK", "PTT",
    "TCDD", "SGK", "KPSS", "YKS", "LGS", "ALES", "MEB", "TCMB", "BDDK", "EPDK", "SPK", "ÖSYM",
    "AVM", "ATM", "PKK", "AKP", "CHP", "MHP", "İYİ", "HDP", "DEM", "SMS", "PDF", "USB", "GPS",
    "TV", "DNA", "PCR", "MR", "EKG", "İTÜ", "YTÜ", "KTÜ", "BBC", "CNN", "NTV", "TL", "ABD'",
    "İETT", "İBB", "ABB", "İMF", "IMF", "AİHM", "AYM", "YSK", "HSK", "MİT", "TÜFE", "ÜFE",
    "GSYH", "SSK", "KYK", "BİM", "ŞOK", "THY", "TEM", "D-100", "CEO", "AI", "IT", "PC", "OK"]), !.

tr_month(1, "ocak"). tr_month(2, "şubat"). tr_month(3, "mart"). tr_month(4, "nisan").
tr_month(5, "mayıs"). tr_month(6, "haziran"). tr_month(7, "temmuz"). tr_month(8, "ağustos").
tr_month(9, "eylül"). tr_month(10, "ekim"). tr_month(11, "kasım"). tr_month(12, "aralık").

%  Nouns that count: a single number word before one is a quantity
%  ("beş kişi" -> "5 kişi"); matched as a prefix ("yılında", "yaşındaki").
tr_counter(W) :- ( nonvar(W) -> W = [F|_], tr_counter_f(F, W), ! ; tr_counter_f(_, W) ).
tr_counter_f('k', "kişi").
tr_counter_f('k', "kez").
tr_counter_f('d', "defa").
tr_counter_f('k', "kere").
tr_counter_f('t', "tane").
tr_counter_f('a', "adet").
tr_counter_f('g', "gün").
tr_counter_f('h', "hafta").
tr_counter_f('a', "ay").
tr_counter_f('y', "yıl").
tr_counter_f('s', "sene").
tr_counter_f('s', "saat").
tr_counter_f('d', "dakika").
tr_counter_f('s', "saniye").
tr_counter_f('y', "yaş").
tr_counter_f('k', "kat").
tr_counter_f('s', "sayfa").
tr_counter_f('n', "numara").
tr_counter_f('p', "puan").
tr_counter_f('g', "gol").
tr_counter_f('o', "oy").
tr_counter_f('a', "asker").
tr_counter_f('ö', "öğrenci").
tr_counter_f('ç', "çocuk").
tr_counter_f('k', "kilo").
tr_counter_f('l', "litre").
tr_counter_f('m', "metre").
tr_counter_f('g', "gram").
tr_counter_f('t', "ton").
tr_counter_f('l', "lira").
tr_counter_f('k', "kuruş").
tr_counter_f('d', "dolar").
tr_counter_f('a', "avro").
tr_counter_f('e', "euro").
tr_counter_f('s', "sterlin").
tr_counter_f('d', "derece").
tr_counter_f('y', "yüzyıl").
tr_counter_f('a', "asır").
tr_counter_f('b', "bölüm").
tr_counter_f('m', "madde").
tr_counter_f('s', "sınıf").
tr_counter_f('p', "parça").
tr_counter_f('p', "porsiyon").
tr_counter_f('b', "bardak").
tr_counter_f('ş', "şişe").
tr_counter_f('p', "paket").
tr_counter_f('k', "kutu").
tr_counter_f('m', "milyon").
tr_counter_f('m', "milyar").
tr_counter_f('b', "bin").
tr_counter_f('a', "aylık").
tr_counter_f('y', "yıllık").
tr_counter_f('g', "günlük").
tr_counter_f('s', "saatlik").
tr_counter_f('d', "dakikalık").
tr_counter_f('h', "haftalık").
tr_counter_f('k', "kilometre").
tr_counter_f('k', "kilogram").
tr_counter_f('s', "santimetre").
tr_counter_f('m', "milimetre").
tr_counter_f('m', "metrekare").
tr_counter_f('h', "hektar").
tr_counter_f('d', "dönüm").
tr_counter_f('m', "mililitre").
tr_counter_f('l', "liralık").
tr_counter_f('d', "dolarlık").
tr_counter_f('k', "kişilik").
tr_counter_f('k', "katlı").
tr_counter_f('o', "odalı").
tr_counter_f('y', "yaşında").
tr_counter_f('n', "nüfus").
tr_counter_f('ş', "şehit").
tr_counter_f('y', "yaralı").
tr_counter_f('ö', "ölü").
tr_counter_f('v', "vaka").
tr_counter_f('m', "maç").
tr_counter_f('g', "galibiyet").
tr_counter_f('s', "set").
tr_counter_f('t', "tur").
tr_counter_f('e', "etap").
tr_counter_f('e', "ev").
tr_counter_f('d', "daire").
tr_counter_f('o', "oda").
tr_counter_f('a', "araç").
tr_counter_f('k', "kurban").
tr_counter_f('p', "personel").
tr_counter_f('i', "işçi").
tr_counter_f('k', "katılımcı").
tr_counter_f('s', "seçmen").
tr_counter_f('t', "tl").
tr_counter_f('d', "doz").
tr_counter_f('h', "hap").
tr_counter_f('b', "bölge").
tr_counter_f('i', "il").
tr_counter_f('i', "ilçe").
tr_counter_f('ş', "şehir").
tr_counter_f('ü', "ülke").
tr_counter_f('p', "proje").
tr_counter_f('s', "soru").


%  Words that are numbers only by accident; as a single word they need a
%  counter after them: "yedi" (ate), "altı" (under), "yüz" (face, swim),
%  "bin" (get on), "on" ("onu", "onda": him, at it), "bir" (a, one).

tr_filler(W) :- memberchk(W, ["ıı", "ııı", "ıııı", "ı", "ee", "eee", "eeee", "e-e", "hmm", "hım",
    "hımm", "ım", "ımm", "mm", "mmm", "aa", "aaa", "eh", "ehh", "öö", "ööö"]), !.

tr_symbol_word("&", "ve").
tr_symbol_word("+", "artı").
tr_symbol_word("=", "eşittir").
tr_symbol_word("×", "çarpı").
tr_symbol_word("÷", "bölü").
tr_symbol_word("±", "artı eksi").
tr_symbol_word("≈", "yaklaşık").
tr_symbol_word("~", "yaklaşık").
tr_symbol_word("№", "numara").
tr_symbol_word("§", "paragraf").
tr_symbol_word("@", "et").
tr_symbol_word("<", "küçüktür").
tr_symbol_word(">", "büyüktür").
tr_symbol_word("≤", "küçük eşittir").
tr_symbol_word("≥", "büyük eşittir").
tr_symbol_word("≠", "eşit değildir").

%  Capitalized nouns an ordinal "N." may come before ("1. Dünya Savaşı").
tr_ordinal_noun(W) :- memberchk(W, ["Dünya", "Lig", "Ordu", "Kolordu", "Tümen", "Murat", "Mehmet",
    "Selim", "Süleyman", "Abdülhamit", "Abdülhamid", "Ahmet", "Mahmut", "Bayezid", "Beyazıt",
    "Osman", "Mustafa", "Meşrutiyet", "Cumhuriyet", "Haçlı", "Viyana", "Balkan", "Dönem",
    "Sınıf", "Kat", "Bölüm", "Kısım", "Madde", "Uluslararası", "Ulusal", "Türkiye", "Yasama",
    "Kuşak", "Etap", "Hafta", "Gün", "Tur", "Yüzyıl", "Louis", "Henry", "Charles", "George",
    "Elizabeth", "Napolyon", "Katerina", "Petro", "Frederik", "Ağır", "Hafif", "Büyük",
    "Küçük", "Cadde", "Sokak", "Bulvar", "Blok", "Ünite", "Sezon", "Köprü", "Havalimanı", "Organize", "Sanayi", "Alay", "Filo", "Kongre", "Kurultay", "Olağan", "Olağanüstü", "Festival", "Avrupa", "Asya", "Akdeniz", "Kalkınma", "Beş", "Mahmud", "Bayezıt", "Murad", "Orhan", "İbrahim", "Abdülaziz", "Abdülmecid", "Abdülmecit", "Vahdettin", "Reşad", "Mehmed", "Kılıçarslan", "Alparslan", "Asliye", "Sulh", "İdare", "Vergi", "Ceza", "Hukuk", "Noter", "Bölge", "Tugay"]), !.

%  Foreign words and brands read the Turkish way (lowercase keys, Latin i).
tr_foreign(W, R) :- tr_foreign_(W, R), !.
tr_foreign_("google", "gugıl"). tr_foreign_("youtube", "yutub"). tr_foreign_("facebook", "feysbuk").
tr_foreign_("instagram", "instagram"). tr_foreign_("whatsapp", "vatsap"). tr_foreign_("twitter", "tivitır").
tr_foreign_("iphone", "ayfon"). tr_foreign_("ipad", "aypad"). tr_foreign_("apple", "epıl").
tr_foreign_("microsoft", "maykrosoft"). tr_foreign_("windows", "vindovs"). tr_foreign_("netflix", "netfliks").
tr_foreign_("android", "android"). tr_foreign_("chatgpt", "çet ci pi ti"). tr_foreign_("openai", "opın ey ay").
tr_foreign_("linkedin", "linktın"). tr_foreign_("spotify", "spotifay"). tr_foreign_("skype", "skayp").
tr_foreign_("excel", "eksel"). tr_foreign_("powerpoint", "pavırpoynt"). tr_foreign_("email", "imeyl").
tr_foreign_("e-mail", "imeyl"). tr_foreign_("online", "onlayn"). tr_foreign_("offline", "oflayn").
tr_foreign_("wifi", "vayfay"). tr_foreign_("wi-fi", "vayfay"). tr_foreign_("bluetooth", "bılutut").
tr_foreign_("smartphone", "sımartfon"). tr_foreign_("laptop", "leptop"). tr_foreign_("startup", "startap").
tr_foreign_("playstation", "pleysteyşın"). tr_foreign_("xbox", "ekboks"). tr_foreign_("nvidia", "enviya").
tr_foreign_("mcdonald", "mekdonıld"). tr_foreign_("starbucks", "starbaks"). tr_foreign_("nike", "nayki").
tr_foreign_("uber", "ubır"). tr_foreign_("airbus", "erbas"). tr_foreign_("boeing", "boing").
tr_foreign_("volkswagen", "folksvagen"). tr_foreign_("mercedes", "mersedes"). tr_foreign_("hyundai", "hünday").
tr_foreign_("renault", "reno"). tr_foreign_("peugeot", "pejo"). tr_foreign_("citroen", "sitroen").
tr_foreign_("youtuber", "yutubır"). tr_foreign_("podcast", "podkest"). tr_foreign_("influencer", "influensır").
tr_foreign_("hashtag", "heştek"). tr_foreign_("selfie", "selfi"). tr_foreign_("cloud", "klaud").
tr_foreign_("server", "sörvır"). tr_foreign_("update", "apdeyt"). tr_foreign_("download", "davnlod").
tr_foreign_("upload", "aplod"). tr_foreign_("browser", "bravzır"). tr_foreign_("chrome", "kırom").
tr_foreign_("firefox", "fayırfoks"). tr_foreign_("linux", "linuks"). tr_foreign_("macbook", "mekbuk").
tr_foreign_("airpods", "erpods"). tr_foreign_("tiktok", "tiktok"). tr_foreign_("zoom", "zum").
tr_foreign_("amazon", "amazon"). tr_foreign_("tesla", "tesla"). tr_foreign_("intel", "intel").
tr_foreign_("software", "softver"). tr_foreign_("hardware", "hardver"). tr_foreign_("feedback", "fidbek").
tr_foreign_("meeting", "miting"). tr_foreign_("deadline", "dedlayn"). tr_foreign_("team", "tim").
tr_foreign_("coca-cola", "koka kola"). tr_foreign_("weekend", "vikend"). tr_foreign_("shopping", "şoping").
tr_foreign_("airbnb", "er bi en bi"). tr_foreign_("paypal", "peypal"). tr_foreign_("bitcoin", "bitkoin").
tr_foreign_("blockchain", "blokçeyn"). tr_foreign_("gmail", "cimeyl"). tr_foreign_("outlook", "autluk").
