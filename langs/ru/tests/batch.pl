:- encoding(utf8).
% Reads lines from stdin, prints one result per line.
%   swipl tests/batch.pl tn|itn|asr|asr_drop|flag [Key=Value ...]
:- use_module('../rutn').
:- initialization(main, main).
main :-
    current_prolog_flag(argv, [Mode|Os0]),
    maplist([A, K=V]>>(atomic_list_concat([K, V], '=', A)), Os0, Os),
    set_stream(user_input, encoding(utf8)), set_stream(user_output, encoding(utf8)),
    repeat, read_line_to_string(user_input, L),
    (   L == end_of_file -> !
    ;   ( catch(run(Mode, Os, L, T), E, (print_message(error, E), T = "<ERROR>")) -> true ; T = "<FAILED>" ),
        format("~s~n", [T]), flush_output, fail
    ).
run(tn, O, L, T) :- normalize(O, L, T).
run(itn, _, L, T) :- denormalize(L, T).
run(asr, _, L, T) :- denormalize_asr(L, T).
run(asr_drop, _, L, T) :- denormalize_asr([fillers(drop)], L, T).
run(flag, _, L, T) :-
    flag_uncertain(L, Spans),
    findall(X, ( member(span(A, B, _, _, C, _), Spans), format(string(X), "~d:~d:~w", [A, B, C]) ), Xs),
    atomic_list_concat(Xs, '|', At), atom_string(At, T).
