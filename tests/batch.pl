:- encoding(utf8).
% Reads lines from stdin, prints one result per line (as the Rust example does).
%   swipl tests/batch.pl tn|itn|asr|asr_drop|asr_punct|flag|segments [languages=ru,en] [default_language=ru] [foreign_words=host]
:- use_module('../mixtn').
:- initialization(main, main).
main :-
    current_prolog_flag(argv, [Mode|Os0]),
    maplist(arg_opt, Os0, Os),
    set_stream(user_input, encoding(utf8)), set_stream(user_output, encoding(utf8)),
    repeat, read_line_to_string(user_input, L),
    (   L == end_of_file -> !
    ;   ( catch(run(Mode, Os, L, T), E, (print_message(error, E), T = "<ERROR>")) -> true ; T = "<FAILED>" ),
        format("~s~n", [T]), flush_output, fail
    ).
arg_opt(A, K=V) :-
    atomic_list_concat([K, V0], '=', A),
    ( K == languages -> atomic_list_concat(V, ',', V0) ; V = V0 ).
run(tn, O, L, T) :- normalize(O, L, T).
run(itn, O, L, T) :- denormalize(O, L, T).
run(asr, O, L, T) :- denormalize_asr(O, L, T).
run(asr_drop, O, L, T) :- denormalize_asr([fillers(drop)|O], L, T).
run(asr_punct, O, L, T) :- denormalize_asr([fillers(drop), punctuate(true)|O], L, T).
run(flag, O, L, T) :-
    flag_uncertain(O, L, Spans),
    findall(X, ( member(span(A, B, _, _, C, _), Spans), format(string(X), "~d:~d:~w", [A, B, C]) ), Xs),
    atomic_list_concat(Xs, '|', At), atom_string(At, T).
run(segments, O, L, T) :-
    segments(O, L, Segs),
    findall(X, ( member(seg(Lg, _, _, S, Ev), Segs), ( Ev == true -> Q = "" ; Q = "?" ), format(string(X), "~w~s:~s", [Lg, Q, S]) ), Xs),
    atomic_list_concat(Xs, ' | ', At), atom_string(At, T).
