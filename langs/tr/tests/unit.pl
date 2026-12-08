:- encoding(utf8).
% Run: swipl -g run_tests -t halt tests/unit.pl
:- use_module('../trtn').
:- use_module('../lib/tr_numbers').
:- use_module('../lib/tr_chars').
:- use_module(library(plunit)).

:- begin_tests(numbers).
w(N, S) :- tr_cardinal_words(N, Ws), maplist([W, A]>>atom_chars(A, W), Ws, As), atomic_list_concat(As, ' ', A), atom_string(A, S).
o(N, S) :- tr_ordinal_words(N, Ws), maplist([W, A]>>atom_chars(A, W), Ws, As), atomic_list_concat(As, ' ', A), atom_string(A, S).
test(cardinals) :-
    forall(member(N-S, [0-"sıfır", 100-"yüz", 1000-"bin", 1001-"bin bir", 2024-"iki bin yirmi dört",
                        101000-"yüz bir bin", 1000000-"bir milyon", 2300000-"iki milyon üç yüz bin"]),
           assertion(w(N, S))).
test(ordinals) :-
    forall(member(N-S, [1-"birinci", 2-"ikinci", 3-"üçüncü", 4-"dördüncü", 6-"altıncı", 9-"dokuzuncu",
                        40-"kırkıncı", 100-"yüzüncü", 21-"yirmi birinci", 1000000-"bir milyonuncu"]),
           assertion(o(N, S))).
test(parse) :-
    string_chars("iki", A), string_chars("bin", B), string_chars("yirmi", C), string_chars("dörtte", D),
    tr_cardinal_suffixed(N, Suf, [A, B, C, D], []), assertion(N == 2024), assertion(Suf == [t, e]).
test(harmony) :-
    forall(member(Stem-Suf-Out, ["lira"-"ye"-"ya", "kuruş"-"de"-"ta", "kilometre"-"ye"-"ye", "lira"-"ın"-"nın",
                                 "kilogram"-"ya"-"a", "dolar"-"a"-"a"]),
           ( string_chars(Stem, S), string_chars(Suf, X), tr_reharmonize(S, X, O), string_chars(OS, O),
             assertion(OS == Out) )).
test(roman) :- string_chars("XXI", R), tr_roman(R, N), assertion(N == 21).
:- end_tests(numbers).

:- begin_tests(api).
test(tokenize) :-
    tokenize("Ankara'da 1.250,50 TL.", T),
    assertion(T == [sub(0, 9, "Ankara'da"), sub(10, 18, "1.250,50"), sub(19, 21, "TL"), sub(21, 22, ".")]).
test(sentences) :-
    split_sentences("Dr. Ali geldi. 3. sınıf öğrencisi! Nasılsın?", S),
    assertion(S == [sub(0, 14, "Dr. Ali geldi."), sub(15, 38, "3. sınıf öğrencisi!"), sub(39, 50, "Nasılsın?")]).
test(round_trip) :-
    forall(member(T, ["2024'te", "%50'ye", "12,50 TL", "saat 14:30'da", "21. yüzyıl", "5 km'den", "0532 123 45 67"]),
           ( normalize(T, S), denormalize(S, B), assertion(B == T) )).
test(ambiguous_words_stay) :-
    forall(member(T, ["o yedi", "masanın altı", "yüzünü yıkadı", "otobüse bin", "onu gördüm", "bir gün", "üç kardeş"]),
           ( denormalize(T, B), assertion(B == T) )).
test(asr) :-
    denormalize_asr("dokuza çeyrek var", A), assertion(A == "8:45"),
    denormalize_asr([fillers(drop)], "ııı iki buçuk milyon lira", B), assertion(B == "2,5 milyon TL").
test(batch) :-
    normalize_batch([], ["5 kg", "%10"], O), assertion(O == ["beş kilogram", "yüzde on"]).
:- end_tests(api).
