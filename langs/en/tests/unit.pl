:- encoding(utf8).
% Run: swipl -g run_tests -t halt tests/unit.pl
:- use_module('../entn').
:- use_module('../lib/en_numbers').
:- use_module(library(plunit)).

:- begin_tests(numbers).
s(Ws, S) :- maplist([W, A]>>atom_chars(A, W), Ws, As), atomic_list_concat(As, ' ', A), atom_string(A, S).
test(cardinals) :- forall(member(N-S, [105-"one hundred five", 1000000-"one million", 21-"twenty one"]),
    ( en_card_words(N, false, Ws), s(Ws, X), assertion(X == S) )).
test(years) :- forall(member(N-S, [1990-"nineteen ninety", 1905-"nineteen oh five", 2005-"two thousand five", 2024-"twenty twenty four"]),
    ( en_year_words(N, Ws), s(Ws, X), assertion(X == S) )).
test(ordinals) :- forall(member(N-S, [1-"first", 12-"twelfth", 20-"twentieth", 21-"twenty first"]),
    ( en_ord_words(N, false, Ws), s(Ws, X), assertion(X == S) )).
:- end_tests(numbers).

:- begin_tests(api).
test(tn) :- forall(member(T-E, ["$1.50"-"one dollar and fifty cents", "in 1990"-"in nineteen ninety", "21st"-"twenty first",
                                "3:30 pm"-"three thirty p m", "Henry VIII"-"Henry the eighth", "5 km"-"five kilometers"]),
    ( normalize(T, O), assertion(O == E) )).
test(round_trip) :- forall(member(T, ["$25", "50%", "5 km", "March 15, 2024", "in 1990", "21st", "(555) 123-4567"]),
    ( normalize(T, S), denormalize(S, B), assertion(B == T) )).
test(words_stay) :- forall(member(T, ["one of them", "i have three kids"]), ( denormalize(T, B), assertion(B == T) )).
test(asr) :- denormalize_asr("quarter to five", A), assertion(A == "4:45"),
    denormalize_asr([fillers(drop)], "um a hundred dollars", B), assertion(B == "$100").
test(tokenize) :- tokenize("It's $5.", T), assertion(T == [sub(0, 4, "It's"), sub(5, 6, "$"), sub(6, 7, "5"), sub(7, 8, ".")]).
test(sentences) :- split_sentences("Dr. Smith came. He left!", S), assertion(S == [sub(0, 15, "Dr. Smith came."), sub(16, 24, "He left!")]).
:- end_tests(api).
