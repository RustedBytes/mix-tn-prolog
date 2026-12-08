:- encoding(utf8).
% Gold sets: tests/gold/{tn,itn,asr}.tsv, lines Input <TAB> Expected [<TAB> Options].
%   swipl tests/gold.pl            all three
% tn options: Key=Value[,Key=Value]; itn: symbols; asr: drop, punct, vocab:W;W (comma-separated).
% ASR inputs are also tried with a capital first letter (same output, capitalized).
:- use_module('../trtn').
:- initialization(main, main).

main :-
    set_stream(user_output, encoding(utf8)),
    foldl(run_file, [tn, itn, asr, flag], 0-0, Ok-N),
    format("TOTAL ~d/~d~n", [Ok, N]),
    ( Ok =:= N -> halt(0) ; halt(1) ).

run_file(Mode, Ok0-N0, Ok-N) :-
    format(atom(F), 'tests/gold/~w.tsv', [Mode]),
    read_file_to_string(F, S, [encoding(utf8)]),
    split_string(S, "\n", "", Ls0), exclude(==(""), Ls0, Ls),
    foldl(case(Mode), Ls, 0-0, FOk-FN),
    format("~w: ~d/~d~n", [Mode, FOk, FN]),
    Ok is Ok0 + FOk, N is N0 + FN.

case(Mode, Line, Ok0-N0, Ok-N) :-
    split_string(Line, "\t", "", [In|Rest0]), ( Rest0 = [Exp|Rest] -> true ; Exp = "", Rest = [] ),
    ( Rest = [O|_] -> true ; O = "" ),
    findall(I-E, variant(Mode, O, In, Exp, I, E), Vs),
    foldl(check(Mode, O), Vs, Ok0-N0, Ok-N).

variant(_, _, In, Exp, In, Exp).
variant(asr, "", In, Exp, I, E) :- cap(In, I), I \== In, cap(Exp, E).

check(Mode, O, In-Exp, Ok0-N0, Ok-N) :-
    N is N0 + 1,
    ( catch(run(Mode, O, In, Out), _, fail) -> true ; Out = "<FAILED>" ),
    (   Out == Exp -> Ok is Ok0 + 1
    ;   Ok = Ok0, format("FAIL [~w] ~s~n  got  ~s~n  want ~s~n", [Mode, In, Out, Exp])
    ).

run(tn, O, In, Out) :- opts(O, Os), normalize(Os, In, Out).
run(itn, "symbols", In, Out) :- !, denormalize([currency_symbols(true)], In, Out).
run(itn, _, In, Out) :- denormalize(In, Out).
run(asr, O, In, Out) :- asr_opts(O, Os), denormalize_asr(Os, In, Out).

run(flag, _, In, Out) :-
    flag_uncertain(In, Spans),
    findall(X, ( member(span(A, B, _, _, C, _), Spans), format(string(X), "~d:~d:~w", [A, B, C]) ), Xs),
    atomic_list_concat(Xs, '|', At), atom_string(At, Out).

%  asr options: drop, punct, vocab:Word;Word
asr_opts("", []) :- !.
asr_opts(S, Os) :- split_string(S, ",", " ", Ps), maplist(asr_opt, Ps, Os).
asr_opt("drop", fillers(drop)) :- !.
asr_opt("punct", punctuate(true)) :- !.
asr_opt(P, asr_vocabulary(Ws)) :- string_concat("vocab:", L, P), split_string(L, ";", "", Ws).
opts("", []) :- !.
opts(S, Os) :- split_string(S, ",", " ", Ps), maplist(opt, Ps, Os).
opt(P, K=V) :- split_string(P, "=", "", [KS, VS]), atom_string(K, KS), atom_string(V, VS).

cap(S, C) :- string_chars(S, [F|R]), upcase_first(F, U), string_chars(C, [U|R]).
upcase_first('i', 'İ') :- !.
upcase_first('ı', 'I') :- !.
upcase_first(F, U) :- upcase_atom(F, U).
