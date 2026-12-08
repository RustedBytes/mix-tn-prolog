%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(pl_lexicon, [ pl_unit/2, pl_currency/3, pl_paradigm/2, pl_adj_form/4,
                        pl_abbreviation/3, pl_letter_name/2, pl_word_acronym/2, pl_known_acronym/1,
                        pl_month/3, pl_counter/1, pl_prep_case/2, pl_filler/1, pl_symbol_word/2,
                        pl_foreign/2, pl_ordinal_noun/3, pl_compound_root/1, pl_scale_abbr/2,
                        pl_mp_noun/1, pl_fem_plural/1, pl_collective_noun/1, pl_noun_form/3 ]).
:- use_module(pl_chars).
:- use_module(pl_numbers).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  Polish lexicons.

    Nouns are given by class; pl_paradigm(Class, p(Sg, Pl)) gives the six
    singular and six plural forms (nom gen dat acc ins loc).
    pl_unit(Written, u(NounClass, Gender, Adjective, After)): Gender m|ma|f|n;
    Adjective none | Stem of a hard adjective after the noun ("kwadratowy");
    After: fixed words ("Celsjusza").
*/

% ---- declension ------------------------------------------------------------------

%  Masculine inanimate: m(Stem, GenSgEnding, LocSg), plural -y/-i, -ów.
pl_paradigm(m(S, Ge, L), p([S, G, D, S, I, L], [NP, GP, DP, NP, IP, PP])) :-
    a(S, Ge, G), a(S, "owi", D), ins_m(S, I),
    pl_y(S, NP), a(S, "ów", GP), a(S, "om", DP), a(S, "ami", IP), a(S, "ach", PP).
%  Masculine animate: the accusative singular is the genitive.
pl_paradigm(ma(S, Ge, L), p([S, G, D, G, I, L], Pl)) :- pl_paradigm(m(S, Ge, L), p([_, G, D, _, I, _], Pl)).
pl_paradigm(ind(W), p([W, W, W, W, W, W], [W, W, W, W, W, W])).
pl_paradigm(adj(S), p(Sg, Pl)) :-                           % "złoty": declined as an adjective
    maplist(a(S), ["y", "ego", "emu", "ego", "ym", "ym"], Sg), pl_ord_end(hard, pl, PE), maplist(a(S), PE, Pl).
pl_paradigm(x(Sg, Pl), p(Sg, Pl)).
%  "procent" after numbers stays "procent": "pięć procent", "dwa procent".
pl_paradigm(procent, p(["procent", "procentu", "procentowi", "procent", "procentem", "procencie"],
                       ["procent", "procent", "procentom", "procent", "procentami", "procentach"])).
%  Feminine in -a: f(Stem, GenSgEnd, DatLocSg, GenPl)
pl_paradigm(f(S, Ge, DL, GP), p([N, G, DL, Ac, I, DL], [G, GP, DP, G, IP, PP])) :-
    a(S, "a", N), a(S, Ge, G), a(S, "ę", Ac), a(S, "ą", I),
    a(S, "om", DP), a(S, "ami", IP), a(S, "ach", PP).

a(S, E, W) :- append(S, E, W).
pl_y(S, W) :- last(S, C), memberchk(C, "kg"), !, a(S, "i", W).
pl_y(S, W) :- a(S, "y", W).
ins_m(S, W) :- last(S, C), memberchk(C, "kg"), !, a(S, "iem", W).
ins_m(S, W) :- a(S, "em", W).

%  Hard adjectives after a unit noun: GN = m|f|n|pl.
pl_adj_form(S, GN, C, W) :- pl_ord_end(hard, GN, Es), pl_case_index(C, I), nth1(I, Es, E), a(S, E, W).

% ---- units ---------------------------------------------------------------------------

unit_noun("metr", m("metr", "a", "metrze")).
unit_noun("kilometr", m("kilometr", "a", "kilometrze")).
unit_noun("centymetr", m("centymetr", "a", "centymetrze")).
unit_noun("milimetr", m("milimetr", "a", "milimetrze")).
unit_noun("mikrometr", m("mikrometr", "a", "mikrometrze")).
unit_noun("nanometr", m("nanometr", "a", "nanometrze")).
unit_noun("hektar", m("hektar", "a", "hektarze")).
unit_noun("kilogram", m("kilogram", "a", "kilogramie")).
unit_noun("gram", m("gram", "a", "gramie")).
unit_noun("dekagram", m("dekagram", "a", "dekagramie")).
unit_noun("miligram", m("miligram", "a", "miligramie")).
unit_noun("mikrogram", m("mikrogram", "a", "mikrogramie")).
unit_noun("litr", m("litr", "a", "litrze")).
unit_noun("mililitr", m("mililitr", "a", "mililitrze")).
unit_noun("bajt", m("bajt", "a", "bajcie")).
unit_noun("kilobajt", m("kilobajt", "a", "kilobajcie")).
unit_noun("megabajt", m("megabajt", "a", "megabajcie")).
unit_noun("gigabajt", m("gigabajt", "a", "gigabajcie")).
unit_noun("terabajt", m("terabajt", "a", "terabajcie")).
unit_noun("megabit", m("megabit", "a", "megabicie")).
unit_noun("gigabit", m("gigabit", "a", "gigabicie")).
unit_noun("wat", m("wat", "a", "wacie")).
unit_noun("kilowat", m("kilowat", "a", "kilowacie")).
unit_noun("megawat", m("megawat", "a", "megawacie")).
unit_noun("gigawat", m("gigawat", "a", "gigawacie")).
unit_noun("wolt", m("wolt", "a", "wolcie")).
unit_noun("kilowolt", m("kilowolt", "a", "kilowolcie")).
unit_noun("amper", m("amper", "a", "amperze")).
unit_noun("bar", m("bar", "a", "barze")).
unit_noun("herc", x(["herc", "herca", "hercowi", "herc", "hercem", "hercu"], ["herce", "herców", "hercom", "herce", "hercami", "hercach"])).
unit_noun("kiloherc", x(["kiloherc", "kiloherca", "kilohercowi", "kiloherc", "kilohercem", "kilohercu"], ["kiloherce", "kiloherców", "kilohercom", "kiloherce", "kilohercami", "kilohercach"])).
unit_noun("megaherc", x(["megaherc", "megaherca", "megahercowi", "megaherc", "megahercem", "megahercu"], ["megaherce", "megaherców", "megahercom", "megaherce", "megahercami", "megahercach"])).
unit_noun("gigaherc", x(["gigaherc", "gigaherca", "gigahercowi", "gigaherc", "gigahercem", "gigahercu"], ["gigaherce", "gigaherców", "gigahercom", "gigaherce", "gigahercami", "gigahercach"])).
unit_noun("decybel", x(["decybel", "decybela", "decybelowi", "decybel", "decybelem", "decybelu"], ["decybele", "decybeli", "decybelom", "decybele", "decybelami", "decybelach"])).
unit_noun("hektopaskal", x(["hektopaskal", "hektopaskala", "hektopaskalowi", "hektopaskal", "hektopaskalem", "hektopaskalu"], ["hektopaskale", "hektopaskali", "hektopaskalom", "hektopaskale", "hektopaskalami", "hektopaskalach"])).
unit_noun("promil", x(["promil", "promila", "promilowi", "promil", "promilem", "promilu"], ["promile", "promili", "promilom", "promile", "promilami", "promilach"])).
unit_noun("stopień", x(["stopień", "stopnia", "stopniowi", "stopień", "stopniem", "stopniu"], ["stopnie", "stopni", "stopniom", "stopnie", "stopniami", "stopniach"])).
unit_noun("procent", procent).
unit_noun("tona", f("ton", "y", "tonie", "ton")).
unit_noun("godzina", f("godzin", "y", "godzinie", "godzin")).
unit_noun("minuta", f("minut", "y", "minucie", "minut")).
unit_noun("sekunda", f("sekund", "y", "sekundzie", "sekund")).
unit_noun("milisekunda", f("milisekund", "y", "milisekundzie", "milisekund")).
unit_noun("sztuka", f("sztuk", "i", "sztuce", "sztuk")).
unit_noun("osoba", f("osob", "y", "osobie", "osób")).
unit_noun("kilowatogodzina", f("kilowatogodzin", "y", "kilowatogodzinie", "kilowatogodzin")).
unit_noun("miliamperogodzina", f("miliamperogodzin", "y", "miliamperogodzinie", "miliamperogodzin")).
unit_noun("kilokaloria", x(["kilokaloria", "kilokalorii", "kilokalorii", "kilokalorię", "kilokalorią", "kilokalorii"], ["kilokalorie", "kilokalorii", "kilokaloriom", "kilokalorie", "kilokaloriami", "kilokaloriach"])).
unit_noun("koń", x(["koń", "konia", "koniowi", "konia", "koniem", "koniu"], ["konie", "koni", "koniom", "konie", "końmi", "koniach"])).

pl_unit(W, u(NC, G, A, After)) :- unit_(W, N, G, A, After), unit_noun(N, NC).

%  pl_noun_form(+Word, -GN, -Case): a form of a known noun (units, ordinal nouns).
pl_noun_form(W, GN, C) :-
    W = [F|_], known_noun(G, NC), pl_paradigm(NC, p(Sg, Pl)), Sg = [[F|_]|_],
    ( nth1(I, Sg, W), GN0 = G ; nth1(I, Pl, W), GN0 = pl ), pl_case_index(C, I),
    ( GN0 == ma -> GN = m ; GN = GN0 ).
known_noun(G, NC) :- unit_(_, N, G, _, _), unit_noun(N, NC).
known_noun(G, NC) :- pl_ordinal_noun(_, G, NC).
unit_("km", "kilometr", m, none, []).
unit_("m", "metr", m, none, []).
unit_("cm", "centymetr", m, none, []).
unit_("mm", "milimetr", m, none, []).
unit_("µm", "mikrometr", m, none, []).
unit_("nm", "nanometr", m, none, []).
unit_("km²", "kilometr", m, "kwadratow", []).
unit_("m²", "metr", m, "kwadratow", []).
unit_("cm²", "centymetr", m, "kwadratow", []).
unit_("m³", "metr", m, "sześcienn", []).
unit_("cm³", "centymetr", m, "sześcienn", []).
unit_("ha", "hektar", m, none, []).
unit_("kg", "kilogram", m, none, []).
unit_("g", "gram", m, none, []).
unit_("dag", "dekagram", m, none, []).
unit_("mg", "miligram", m, none, []).
unit_("µg", "mikrogram", m, none, []).
unit_("t", "tona", f, none, []).
unit_("l", "litr", m, none, []).
unit_("ml", "mililitr", m, none, []).
unit_("°C", "stopień", m, none, ["Celsjusza"]).
unit_("℃", "stopień", m, none, ["Celsjusza"]).
unit_("°F", "stopień", m, none, ["Fahrenheita"]).
unit_("°", "stopień", m, none, []).
unit_("%", "procent", m, none, []).
unit_("‰", "promil", m, none, []).
unit_("h", "godzina", f, none, []).
unit_("godz.", "godzina", f, none, []).
unit_("min", "minuta", f, none, []).
unit_("min.", "minuta", f, none, []).
unit_("s", "sekunda", f, none, []).
unit_("sek.", "sekunda", f, none, []).
unit_("ms", "milisekunda", f, none, []).
unit_("B", "bajt", m, none, []).
unit_("kB", "kilobajt", m, none, []).
unit_("KB", "kilobajt", m, none, []).
unit_("MB", "megabajt", m, none, []).
unit_("GB", "gigabajt", m, none, []).
unit_("TB", "terabajt", m, none, []).
unit_("W", "wat", m, none, []).
unit_("kW", "kilowat", m, none, []).
unit_("MW", "megawat", m, none, []).
unit_("GW", "gigawat", m, none, []).
unit_("kWh", "kilowatogodzina", f, none, []).
unit_("V", "wolt", m, none, []).
unit_("kV", "kilowolt", m, none, []).
unit_("A", "amper", m, none, []).
unit_("mAh", "miliamperogodzina", f, none, []).
unit_("Hz", "herc", m, none, []).
unit_("kHz", "kiloherc", m, none, []).
unit_("MHz", "megaherc", m, none, []).
unit_("GHz", "gigaherc", m, none, []).
unit_("dB", "decybel", m, none, []).
unit_("hPa", "hektopaskal", m, none, []).
unit_("bar", "bar", m, none, []).
unit_("kcal", "kilokaloria", f, none, []).
unit_("KM", "koń", ma, "mechaniczn", []).
unit_("szt.", "sztuka", f, none, []).
unit_("szt", "sztuka", f, none, []).
unit_("os.", "osoba", f, none, []).
unit_("km/h", "kilometr", m, none, ["na", "godzinę"]).
unit_("m/s", "metr", m, none, ["na", "sekundę"]).
unit_("Mb/s", "megabit", m, none, ["na", "sekundę"]).
unit_("Mbit/s", "megabit", m, none, ["na", "sekundę"]).
unit_("Gb/s", "gigabit", m, none, ["na", "sekundę"]).

%  pl_currency(Written, u(...), SubunitUnit | none)
pl_currency(W, u(NC, G, none, After), Sub) :- cur_(W, NC, G, After, Sub0), ( Sub0 == none -> Sub = none ; cur_sub(Sub0, Sub) ).
cur_sub(grosz, u(x(["grosz", "grosza", "groszowi", "grosz", "groszem", "groszu"], ["grosze", "groszy", "groszom", "grosze", "groszami", "groszach"]), m, none, [])).
cur_sub(cent, u(ma("cent", "a", "cencie"), ma, none, [])).
cur_sub(pens, u(ma("pens", "a", "pensie"), ma, none, [])).
cur_sub(kopiejka, u(f("kopiejk", "i", "kopiejce", "kopiejek"), f, none, [])).
cur_("zł", adj("złot"), ma, [], grosz).
cur_("PLN", adj("złot"), ma, [], grosz).
cur_("gr", x(["grosz", "grosza", "groszowi", "grosz", "groszem", "groszu"], ["grosze", "groszy", "groszom", "grosze", "groszami", "groszach"]), m, [], none).
cur_("$", ma("dolar", "a", "dolarze"), ma, [], cent).
cur_("USD", ma("dolar", "a", "dolarze"), ma, [], cent).
cur_("€", ind("euro"), n, [], cent).
cur_("EUR", ind("euro"), n, [], cent).
cur_("£", ma("funt", "a", "funcie"), ma, [], pens).
cur_("GBP", ma("funt", "a", "funcie"), ma, [], pens).
cur_("CHF", x(["frank", "franka", "frankowi", "franka", "frankiem", "franku"], ["franki", "franków", "frankom", "franki", "frankami", "frankach"]), ma, ["szwajcarskich"], none).
cur_("¥", ma("jen", "a", "jenie"), ma, [], none).
cur_("JPY", ma("jen", "a", "jenie"), ma, [], none).
cur_("₴", f("hrywn", "y", "hrywnie", "hrywien"), f, [], kopiejka).
cur_("UAH", f("hrywn", "y", "hrywnie", "hrywien"), f, [], kopiejka).
cur_("₽", x(["rubel", "rubla", "rublowi", "rubla", "rublem", "rublu"], ["ruble", "rubli", "rublom", "ruble", "rublami", "rublach"]), ma, [], kopiejka).
cur_("RUB", x(["rubel", "rubla", "rublowi", "rubla", "rublem", "rublu"], ["ruble", "rubli", "rublom", "ruble", "rublami", "rublach"]), ma, [], kopiejka).
cur_("CZK", f("koron", "y", "koronie", "koron"), f, ["czeskich"], none).
cur_("₿", ma("bitcoin", "a", "bitcoinie"), ma, [], none).
cur_("BTC", ma("bitcoin", "a", "bitcoinie"), ma, [], none).

%  Scale abbreviations after numbers: "5 mln" -> "pięć milionów".
pl_scale_abbr("tys.", 1000).
pl_scale_abbr("tys", 1000).
pl_scale_abbr("mln", 1000000).
pl_scale_abbr("mln.", 1000000).
pl_scale_abbr("mld", 1000000000).
pl_scale_abbr("mld.", 1000000000).
pl_scale_abbr("bln", 1000000000000).

% ---- prepositions: the case of a number after them --------------------------------
%  (w, we, na, o, po, z, ze, za are decided in pl_tn from what follows)

pl_prep_case(W, C) :- prep_case_(W, C), !.
prep_case_(W, gen) :- memberchk(W, ["do", "od", "ode", "bez", "dla", "u", "około", "ok", "koło", "obok",
    "podczas", "według", "wg", "wśród", "zamiast", "sprzed", "spod", "znad", "spoza", "powyżej", "poniżej",
    "blisko", "oprócz", "prócz", "spośród", "wokół", "wobec", "mimo", "dookoła", "naokoło", "ciągu",
    "trakcie", "rzędu", "z", "ze", "sprzed", "zza", "spomiędzy"]).
prep_case_(W, dat) :- memberchk(W, ["dzięki", "przeciw", "przeciwko", "ku", "wbrew", "naprzeciw", "naprzeciwko"]).
prep_case_(W, acc) :- memberchk(W, ["przez", "ponad", "na", "za", "o", "po", "poprzez", "via"]).
prep_case_(W, ins) :- memberchk(W, ["przed", "między", "pomiędzy", "pod", "nad", "przede", "pode", "nade"]).
prep_case_(W, loc) :- memberchk(W, ["w", "we", "przy"]).

% ---- abbreviations: pl_abbreviation(Written, Spoken, Context) ------------------------
%  Context: any | before_number | after_number | before_capital

pl_abbreviation("np.", "na przykład", any).
pl_abbreviation("itd.", "i tak dalej", any).
pl_abbreviation("itp.", "i tym podobne", any).
pl_abbreviation("tj.", "to jest", any).
pl_abbreviation("tzn.", "to znaczy", any).
pl_abbreviation("tzw.", "tak zwany", any).
pl_abbreviation("m.in.", "między innymi", any).
pl_abbreviation("ok.", "około", any).
pl_abbreviation("ul.", "ulica", any).
pl_abbreviation("al.", "aleja", any).
pl_abbreviation("pl.", "plac", before_capital).
pl_abbreviation("os.", "osiedle", before_capital).
pl_abbreviation("nr", "numer", any).
pl_abbreviation("nr.", "numer", any).
pl_abbreviation("dr", "doktor", before_capital).
pl_abbreviation("prof.", "profesor", any).
pl_abbreviation("mgr", "magister", any).
pl_abbreviation("inż.", "inżynier", any).
pl_abbreviation("hab.", "habilitowany", any).
pl_abbreviation("św.", "święty", any).
pl_abbreviation("ks.", "ksiądz", before_capital).
pl_abbreviation("gen.", "generał", before_capital).
pl_abbreviation("płk", "pułkownik", any).
pl_abbreviation("woj.", "województwo", any).
pl_abbreviation("pow.", "powiat", any).
pl_abbreviation("gm.", "gmina", any).
pl_abbreviation("tel.", "telefon", any).
pl_abbreviation("str.", "strona", before_number).
pl_abbreviation("s.", "strona", before_number).
pl_abbreviation("rozdz.", "rozdział", any).
pl_abbreviation("art.", "artykuł", any).
pl_abbreviation("ust.", "ustęp", any).
pl_abbreviation("pkt", "punkt", any).
pl_abbreviation("pkt.", "punkt", any).
pl_abbreviation("poz.", "pozycja", any).
pl_abbreviation("zob.", "zobacz", any).
pl_abbreviation("por.", "porównaj", any).
pl_abbreviation("wg", "według", any).
pl_abbreviation("ws.", "w sprawie", any).
pl_abbreviation("jw.", "jak wyżej", any).
pl_abbreviation("ww.", "wyżej wymieniony", any).
pl_abbreviation("n.e.", "naszej ery", any).
pl_abbreviation("p.n.e.", "przed naszą erą", any).
pl_abbreviation("godz.", "godzina", before_number).
pl_abbreviation("wyd.", "wydanie", any).
pl_abbreviation("red.", "redakcja", any).
pl_abbreviation("im.", "imienia", any).
pl_abbreviation("ang.", "angielski", any).
pl_abbreviation("łac.", "łaciński", any).
pl_abbreviation("niem.", "niemiecki", any).
pl_abbreviation("br.", "bieżącego roku", any).
pl_abbreviation("b.r.", "bieżącego roku", any).
pl_abbreviation("ub.r.", "ubiegłego roku", any).
pl_abbreviation("min.", "minut", after_number).
pl_abbreviation("sek.", "sekund", after_number).
pl_abbreviation("tys.", "tysięcy", after_number).

% ---- letters --------------------------------------------------------------------------

pl_letter_name(C, N) :- letter_(C, N), !.
letter_('A', "a"). letter_('Ą', "ą"). letter_('B', "be"). letter_('C', "ce"). letter_('Ć', "cie").
letter_('D', "de"). letter_('E', "e"). letter_('Ę', "ę"). letter_('F', "ef"). letter_('G', "gie").
letter_('H', "ha"). letter_('I', "i"). letter_('J', "jot"). letter_('K', "ka"). letter_('L', "el").
letter_('Ł', "eł"). letter_('M', "em"). letter_('N', "en"). letter_('Ń', "eń"). letter_('O', "o").
letter_('Ó', "u kreskowane"). letter_('P', "pe"). letter_('Q', "ku"). letter_('R', "er"). letter_('S', "es").
letter_('Ś', "eś"). letter_('T', "te"). letter_('U', "u"). letter_('V', "fau"). letter_('W', "wu").
letter_('X', "iks"). letter_('Y', "igrek"). letter_('Z', "zet"). letter_('Ź', "ziet"). letter_('Ż', "żet").

%  Acronyms read as words (or with a fixed reading).
pl_word_acronym(A, S) :- ( nonvar(A) -> pl_wacr(A, S), ! ; pl_wacr_list(L), member(A-S, L) ).
pl_wacr(A, S) :- pl_wacr_list(L), memberchk(A-S, L).
pl_wacr_list(["NATO"-"nato", "ZUS"-"zus", "NIK"-"nik", "MON"-"mon", "PESEL"-"pesel", "NIP"-"nip",
    "REGON"-"regon", "UNESCO"-"unesko", "FIFA"-"fifa", "UEFA"-"uefa", "NASA"-"nasa", "PiS"-"pis",
    "LOT"-"lot", "GUS"-"gus", "VAT"-"wat", "PIN"-"pin", "COVID"-"kowid", "IKEA"-"ikea", "OPEC"-"opek",
    "SOR"-"sor", "OIOM"-"ojom", "LED"-"led", "MEN"-"men", "ONZ"-"o en zet", "PKP"-"pe ka pe",
    "BLIK"-"blik", "WOŚP"-"wośp", "PAP"-"pap", "MOPS"-"mops", "PUP"-"pup", "CEPiK"-"cepik"]).

%  Acronyms the ITN writes from letter names ("pe ka o" -> "PKO").
pl_known_acronym(A) :- memberchk(A, ["USA", "UE", "ONZ", "PKP", "PKO", "PZU", "NFZ", "MSZ", "PRL", "RP", "TVP",
    "TVN", "BMW", "WHO", "AGD", "RTV", "SMS", "NBP", "KGHM", "ABW", "CBA", "CBŚ", "DNA", "PKB", "PCK", "SLD",
    "PSL", "KO", "IPN", "KRS", "GPS", "PDF", "PKS", "MPK", "TV", "IT", "AI", "USB", "CEO", "UFO", "BHP",
    "OC", "AC", "PPK", "CIT", "PIT", "ZTM", "SKM", "PGE", "PKN", "IMGW", "KGP", "ZHP", "MZ", "MF", "SA",
    "AWF", "UW", "UJ", "PW", "AGH", "SGH", "KUL", "PAN", "LO"]), !.

% ---- months: pl_month(N, Nominative, Genitive) ------------------------------------------

pl_month(1, "styczeń", "stycznia"). pl_month(2, "luty", "lutego"). pl_month(3, "marzec", "marca").
pl_month(4, "kwiecień", "kwietnia"). pl_month(5, "maj", "maja"). pl_month(6, "czerwiec", "czerwca").
pl_month(7, "lipiec", "lipca"). pl_month(8, "sierpień", "sierpnia"). pl_month(9, "wrzesień", "września").
pl_month(10, "październik", "października"). pl_month(11, "listopad", "listopada"). pl_month(12, "grudzień", "grudnia").

%  Nouns an ordinal agrees with when the number has no suffix ("w 2024 roku",
%  "XXI wiek", "na 3 piętrze"): pl_ordinal_noun(Stem, Gender, Paradigm).
pl_ordinal_noun("rok", m, x(["rok", "roku", "rokowi", "rok", "rokiem", "roku"], ["lata", "lat", "latom", "lata", "latami", "latach"])).
pl_ordinal_noun("wiek", m, x(["wiek", "wieku", "wiekowi", "wiek", "wiekiem", "wieku"], ["wieki", "wieków", "wiekom", "wieki", "wiekami", "wiekach"])).
pl_ordinal_noun("piętr", n, x(["piętro", "piętra", "piętru", "piętro", "piętrem", "piętrze"], ["piętra", "pięter", "piętrom", "piętra", "piętrami", "piętrach"])).
pl_ordinal_noun("klas", f, f("klas", "y", "klasie", "klas")).
pl_ordinal_noun("miejsc", n, x(["miejsce", "miejsca", "miejscu", "miejsce", "miejscem", "miejscu"], ["miejsca", "miejsc", "miejscom", "miejsca", "miejscami", "miejscach"])).
pl_ordinal_noun("roczni", f, x(["rocznica", "rocznicy", "rocznicy", "rocznicę", "rocznicą", "rocznicy"], ["rocznice", "rocznic", "rocznicom", "rocznice", "rocznicami", "rocznicach"])).
pl_ordinal_noun("tysiącleci", n, x(["tysiąclecie", "tysiąclecia", "tysiącleciu", "tysiąclecie", "tysiącleciem", "tysiącleciu"], ["tysiąclecia", "tysiącleci", "tysiącleciom", "tysiąclecia", "tysiącleciami", "tysiącleciach"])).

%  Counted nouns (lowercase stems): a single number word before one is a quantity.
pl_counter(W) :- counter_f(S), append(S, _, W), !.
counter_f(S) :- member(S, ["osób", "osoby", "osoba", "ludzi", "raz", "lat", "lata", "rok", "roku", "dni", "dzień",
    "dnia", "tygodni", "tydzień", "miesią", "miesię", "godzin", "minut", "sekund", "sztuk", "stron", "złot",
    "grosz", "dolar", "euro", "procent", "kilometr", "metr", "kilogram", "gram", "litr", "ton", "stopni",
    "tysi", "milion", "miliard", "dzieci", "dziec", "uczni", "student", "pracownik", "mieszkańc", "punkt",
    "gol", "bramk", "mecz", "miejsc", "dom", "książ", "samochod", "krok", "etap", "pyta", "zadani", "zada",
    "wariant", "rund", "sezon", "odcink", "piętr", "klas", "pokoj", "pokoi", "kawałk", "kwadrans", "noc",
    "porcj", "butel", "kubk", "szklan", "jabł", "członk", "zawodnik", "kandydat", "głos", "mandat", "km", "kg", "zł"]).

%  Masculine personal nouns (genitive plural forms): "dwóch studentów", "pięciu pracowników".
pl_mp_noun(W) :- memberchk(W, ["studentów", "pracowników", "mieszkańców", "uczniów", "zawodników", "piłkarzy",
    "żołnierzy", "lekarzy", "nauczycieli", "ludzi", "mężczyzn", "chłopców", "synów", "braci", "kolegów",
    "przyjaciół", "klientów", "pasażerów", "posłów", "policjantów", "turystów", "uczestników", "pacjentów",
    "kandydatów", "obywateli", "polaków", "gości", "członków", "sędziów", "radnych", "ministrów", "strażaków",
    "ratowników", "górników", "rolników", "autorów", "pisarzy", "aktorów", "graczy", "kibiców", "widzów",
    "słuchaczy", "czytelników", "kierowców", "wykonawców", "inżynierów", "programistów", "naukowców", "badaczy",
    "osadzonych", "zakładników", "rannych", "zabitych", "zmarłych", "senatorów", "biskupów", "księży", "panów"]), !.

%  Feminine plural forms after 2-4 ("dwie godziny", "trzy kobiety").
pl_fem_plural(W) :- memberchk(W, ["godziny", "minuty", "sekundy", "osoby", "kobiety", "strony", "tony", "złotówki",
    "sztuki", "doby", "noce", "rzeczy", "córki", "siostry", "książki", "ulice", "szkoły", "firmy", "drużyny",
    "bramki", "gwiazdki", "lekcje", "wersje", "opcje", "części", "szanse", "próby", "zmiany", "drogi", "nogi",
    "ręce", "dziewczyny", "kategorie", "grupy", "klasy", "rundy", "partie", "połowy", "porażki", "wizyty",
    "tabletki", "butelki", "łyżki", "szklanki", "filiżanki", "raty", "stawki", "sesje", "edycje", "kadencje",
    "linie", "sale", "dzielnice", "matki", "babcie", "żony", "wnuczki", "koleżanki", "pary", "wiadomości",
    "kawy", "herbaty", "pizze", "kanapki", "ofiary", "stacje", "spółki", "umowy", "decyzje",
    "kary", "nagrody", "gminy", "rodziny", "kopie", "płyty", "piosenki", "nuty", "litery",
    "cyfry", "liczby", "odpowiedzi", "wsie", "kostki", "hrywny", "korony", "kilowatogodziny", "kilokalorie"]), !.
pl_fem_plural(W) :- member(S, ["nki", "łki", "rki", "cje", "sje", "zje", "ości", "ice", "dzie"]), append(_, S, W), !.

%  Nouns counted with collective numerals: "dwoje dzieci", "pięciorga dzieci".
pl_collective_noun(W) :- memberchk(W, ["dzieci", "dzieciom", "dziećmi", "dzieciach", "rodzeństwa", "kurcząt", "kociąt", "szczeniąt", "drzwi"]).

pl_filler(W) :- memberchk(W, ["yyy", "yy", "yyyy", "eee", "ee", "eeee", "eh", "ehm", "hmm", "hm", "mhm", "mmm", "em", "ym"]), !.

pl_symbol_word("&", "i").
pl_symbol_word("+", "plus").
pl_symbol_word("=", "równa się").
pl_symbol_word("×", "razy").
pl_symbol_word("÷", "podzielić przez").
pl_symbol_word("±", "plus minus").
pl_symbol_word("≈", "około").
pl_symbol_word("~", "około").
pl_symbol_word("§", "paragraf").
pl_symbol_word("@", "małpa").
pl_symbol_word("<", "mniej niż").
pl_symbol_word(">", "więcej niż").
pl_symbol_word("≤", "mniejsze lub równe").
pl_symbol_word("≥", "większe lub równe").
pl_symbol_word("≠", "różne od").

%  Roots of compound adjectives after "N-" ("5-letni" -> "pięcioletni").
pl_compound_root(R) :- member(S, ["letn", "leci", "pokojow", "osobow", "procentow", "gwiazdkow", "krotn", "dniow",
    "godzinn", "minutow", "sekundow", "tygodniow", "miesięczn", "kilometrow", "metrow", "litrow", "tonow",
    "drzwiow", "biegow", "cylindrow", "calow", "megapikselow", "bitow", "rdzeniow", "piętrow", "tysięczn",
    "stopniow", "punktow", "miejscow", "częściow", "kołow", "osiow", "zmianow", "etapow", "torow", "pasmow",
    "kanałow", "języczn", "wymiarow", "kilogramow", "gramow", "elementow", "członow", "ramienn", "nożn"]),
    append(S, _, R), !.

%  Foreign words read the Polish way (lowercase keys).
pl_foreign(W, R) :- pl_foreign_(W, R), !.
pl_foreign_("google", "gugl"). pl_foreign_("youtube", "jutub"). pl_foreign_("facebook", "fejsbuk").
pl_foreign_("whatsapp", "łotsap"). pl_foreign_("iphone", "ajfon"). pl_foreign_("ipad", "ajpad").
pl_foreign_("apple", "epl"). pl_foreign_("microsoft", "majkrosoft"). pl_foreign_("windows", "łindołs").
pl_foreign_("netflix", "netfliks"). pl_foreign_("wi-fi", "łifi"). pl_foreign_("wifi", "łifi").
pl_foreign_("bluetooth", "blutut"). pl_foreign_("e-mail", "imejl"). pl_foreign_("email", "imejl").
pl_foreign_("online", "onlajn"). pl_foreign_("offline", "oflajn"). pl_foreign_("ok", "okej").
pl_foreign_("okay", "okej"). pl_foreign_("chatgpt", "czat dżi pi ti"). pl_foreign_("openai", "open ej aj").
pl_foreign_("xbox", "iksboks"). pl_foreign_("playstation", "plejstejszyn"). pl_foreign_("spotify", "spotifaj").
pl_foreign_("mcdonald's", "mekdonalds"). pl_foreign_("starbucks", "starbaks"). pl_foreign_("coca-cola", "koka-kola").
pl_foreign_("nike", "najk"). pl_foreign_("github", "githab"). pl_foreign_("python", "pajton").
pl_foreign_("java", "dżawa"). pl_foreign_("javascript", "dżawaskrypt"). pl_foreign_("deadline", "dedlajn").
pl_foreign_("meeting", "miting"). pl_foreign_("feedback", "fidbek"). pl_foreign_("startup", "startap").
pl_foreign_("iphone'a", "ajfona"). pl_foreign_("google'a", "gugla"). pl_foreign_("youtube'a", "jutuba").
pl_foreign_("linkedin", "linkedin"). pl_foreign_("airbnb", "erbienbi"). pl_foreign_("teams", "tims").
pl_foreign_("zoom", "zum"). pl_foreign_("skype", "skajp"). pl_foreign_("excel", "eksel").
pl_foreign_("powerpoint", "pałerpojnt"). pl_foreign_("macbook", "makbuk"). pl_foreign_("uber", "uber").
