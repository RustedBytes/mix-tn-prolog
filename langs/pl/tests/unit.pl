:- encoding(utf8).
% Run: swipl -g run_tests -t halt tests/unit.pl
:- use_module('../pltn').
:- use_module('../lib/pl_numbers').
:- use_module(library(plunit)).

:- begin_tests(numbers).
s(Ws, S) :- maplist([W, A]>>atom_chars(A, W), Ws, As), atomic_list_concat(As, ' ', A), atom_string(A, S).
c(N, G, C, S) :- pl_card_words(N, G, C, Ws), s(Ws, S).
o(N, G, C, S) :- pl_ord_words(N, G, C, Ws), s(Ws, S).
test(cardinals) :-
    forall(member(N-G-C-S, [1-f-acc-"jedną", 2-f-nom-"dwie", 2-mp-nom-"dwóch", 2000-m-ins-"dwoma tysiącami",
                            123456-m-dat-"stu dwudziestu trzem tysiącom czterystu pięćdziesięciu sześciu",
                            5000000-m-gen-"pięciu milionów", 21-m-gen-"dwudziestu jeden", 22000-m-nom-"dwadzieścia dwa tysiące"]),
           assertion(c(N, G, C, S))).
test(ordinals) :-
    forall(member(N-G-C-S, [3-f-gen-"trzeciej", 2-m-nom-"drugi", 2000-m-loc-"dwutysięcznym",
                            2024-m-loc-"dwa tysiące dwudziestym czwartym", 1990-pl-loc-"tysiąc dziewięćset dziewięćdziesiątych",
                            121-n-nom-"sto dwudzieste pierwsze"]), assertion(o(N, G, C, S))).
test(decimals) :-
    once(pl_decimal_words(['3'], ['0', '5'], gen, Ws)), s(Ws, S), assertion(S == "trzech przecinek zero pięć").
test(fractions) :-
    forall(member(A/B-S, [1/2-"jedna druga", 3/4-"trzy czwarte", 5/8-"pięć ósmych"]),
           ( pl_frac_words(A, B, nom, Ws), s(Ws, S0), assertion(S0 == S) )).
:- end_tests(numbers).

:- begin_tests(api).
test(cases) :-
    forall(member(T-E, ["do 5 km"-"do pięciu kilometrów", "z 5 osobami"-"z pięcioma osobami",
                        "o 14:30"-"o czternastej trzydzieści", "w 2024 roku"-"w dwa tysiące dwudziestym czwartym roku",
                        "na 3. piętrze"-"na trzecim piętrze", "2 osoby"-"dwie osoby", "5 studentów"-"pięciu studentów",
                        "3 dzieci"-"troje dzieci", "21 lat"-"dwadzieścia jeden lat"]),
           ( normalize(T, O), assertion(O == E) )).
test(tokenize) :-
    tokenize("Cena 5 zł.", T), assertion(T == [sub(0, 4, "Cena"), sub(5, 6, "5"), sub(7, 10, "zł"), sub(10, 11, ".")]).
test(sentences) :-
    split_sentences("Np. tak. Dobrze?", S), assertion(S == [sub(0, 8, "Np. tak."), sub(9, 16, "Dobrze?")]).
test(round_trip) :-
    forall(member(T, ["do 5 km", "w 2024 roku", "o 14:30", "na 3. piętrze", "12,50 zł", "15 marca 2024 roku", "w XXI wieku", "w latach 90. było"]),
           ( normalize(T, S), denormalize(S, B), assertion(B == T) )).
test(words_stay) :-
    forall(member(T, ["jeden z nich", "mam trzy koty", "pierwszy raz"]), ( denormalize(T, B), assertion(B == T) )).
test(asr) :-
    denormalize_asr("za kwadrans piąta", A), assertion(A == "4:45"),
    denormalize_asr([fillers(drop)], "yyy dwa i pół tysiąca złotych", B), assertion(B == "2500 zł").
:- end_tests(api).
