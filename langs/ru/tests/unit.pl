:- encoding(utf8).
% Run: swipl -g run_tests -t halt tests/unit.pl
:- use_module('../rutn').
:- use_module('../lib/ru_numbers').
:- use_module(library(plunit)).

:- begin_tests(numbers).
s(Ws, S) :- maplist([W, A]>>atom_chars(A, W), Ws, As), atomic_list_concat(As, ' ', A), atom_string(A, S).
c(N, G, C, S) :- ru_card_words(N, G, C, Ws), s(Ws, S).
o(N, G, C, S) :- ru_ord_words(N, G, C, Ws), s(Ws, S).
test(cardinals) :-
    forall(member(N-G-C-S, [1-f-acc-"одну", 2-f-nom-"две", 1000-m-acc-"тысячу", 2000-m-ins-"двумя тысячами",
                            123456-m-dat-"ста двадцати трём тысячам четырёмстам пятидесяти шести",
                            5000000-m-gen-"пяти миллионов"]), assertion(c(N, G, C, S))).
test(ordinals) :-
    forall(member(N-G-C-S, [3-f-gen-"третьей", 40-m-nom-"сороковой", 2000-m-nom-"двухтысячный",
                            2024-m-prep-"две тысячи двадцать четвёртом", 1990-pl-gen-"тысяча девятьсот девяностых",
                            21000-m-nom-"двадцатиоднотысячный"]), assertion(o(N, G, C, S))).
test(decimals) :-
    ru_decimal_words(['3'], ['2', '5'], gen, Ws), s(Ws, S), assertion(S == "трёх целых двадцати пяти сотых").
:- end_tests(numbers).

:- begin_tests(api).
test(cases) :-
    forall(member(T-E, ["до 5 км"-"до пяти километров", "с 5 друзьями"-"с пятью друзьями",
                        "о 3 проектах"-"о трёх проектах", "в 2024 году"-"в две тысячи двадцать четвёртом году",
                        "на 5-м этаже"-"на пятом этаже", "1 неделя"-"одна неделя", "21 год"-"двадцать один год"]),
           ( normalize(T, O), assertion(O == E) )).
test(tokenize) :-
    tokenize("Цена 5 руб.", T), assertion(T == [sub(0, 8, "Цена"), sub(9, 10, "5"), sub(11, 17, "руб"), sub(17, 18, ".")]).
test(sentences) :-
    split_sentences("Т.е. так. Да?", S), assertion(S == [sub(0, 14, "Т.е. так."), sub(15, 20, "Да?")]).
test(round_trip) :-
    forall(member(T, ["до 5 км", "в 2024 году", "в 14:30", "на 5-м этаже", "12,50 руб.", "15 марта 2024 года", "XXI век"]),
           ( normalize(T, S), denormalize(S, B), assertion(B == T) )).
test(words_stay) :-
    forall(member(T, ["он один", "три сильнее", "первый раз"]), ( denormalize(T, B), assertion(B == T) )).
test(asr) :-
    denormalize_asr("без пятнадцати три", A), assertion(A == "2:45"),
    denormalize_asr([fillers(drop)], "ээ полторы тысячи рублей", B), assertion(B == "1500 руб.").
:- end_tests(api).
