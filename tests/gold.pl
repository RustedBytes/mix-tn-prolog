:- encoding(utf8).
% Gold sets: tests/gold/{tn,itn,asr,segments,flag}.tsv, lines Input <TAB> Expected [<TAB> Options].
%   swipl tests/gold.pl
% asr options: drop, punct (comma-separated).
:- use_module('../mixtn').
:- initialization(main, main).

main :-
    set_stream(user_output, encoding(utf8)),
    foldl(run_file, [tn, itn, asr, segments, flag], 0-0, Ok-N),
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
    N is N0 + 1,
    ( catch(run(Mode, O, In, Out), _, fail) -> true ; Out = "<FAILED>" ),
    (   Out == Exp -> Ok is Ok0 + 1
    ;   Ok = Ok0, format("FAIL [~w] ~s~n  got  ~s~n  want ~s~n", [Mode, In, Out, Exp])
    ).

run(tn, _, In, Out) :- normalize(In, Out).
run(itn, _, In, Out) :- denormalize(In, Out).
run(asr, O, In, Out) :- split_string(O, ",", " ", Ps), asr_opts(Ps, Os), denormalize_asr(Os, In, Out).
run(segments, _, In, Out) :-
    segments(In, Segs),
    findall(X, ( member(seg(Lg, _, _, S, Ev), Segs), ( Ev == true -> Q = "" ; Q = "?" ), format(string(X), "~w~s:~s", [Lg, Q, S]) ), Xs),
    atomic_list_concat(Xs, ' | ', At), atom_string(At, Out).
run(flag, _, In, Out) :-
    flag_uncertain(In, Spans),
    findall(X, ( member(span(A, B, _, _, C, _), Spans), format(string(X), "~d:~d:~w", [A, B, C]) ), Xs),
    atomic_list_concat(Xs, '|', At), atom_string(At, Out).
asr_opts([], []).
asr_opts(["drop"|T], [fillers(drop)|O]) :- !, asr_opts(T, O).
asr_opts(["punct"|T], [punctuate(true)|O]) :- !, asr_opts(T, O).
asr_opts([_|T], O) :- asr_opts(T, O).
