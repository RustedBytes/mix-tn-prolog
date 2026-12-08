:- encoding(utf8).
% Every mode on every line, with a time limit: reports errors, failures, timeouts.
%   python3 tests/fuzz.py 2000 1 | swipl tests/fuzz.pl
:- use_module('../mixtn').
:- initialization(main, main).
main :-
    set_stream(user_input, encoding(utf8)), set_stream(user_output, encoding(utf8)),
    read_string(user_input, _, S), split_string(S, "\n", "", Ls),
    foldl(one, Ls, 0-0, N-Bad), format("fuzz: ~d lines, ~d problems~n", [N, Bad]).
one(L, N0-B0, N-B) :-
    N is N0 + 1,
    foldl(mode(L), [tn, itn, asr, flag, seg], B0, B).
mode(L, M, B0, B) :-
    (   catch(call_with_time_limit(20, run(M, L)), E, (format("~w ERROR ~q: ~q~n", [M, L, E]), fail)) -> B = B0
    ;   B is B0 + 1, format("~w FAILED: ~q~n", [M, L])
    ).
run(tn, L) :- normalize(L, O), string(O).
run(itn, L) :- denormalize(L, O), string(O).
run(asr, L) :- denormalize_asr([fillers(drop), punctuate(true)], L, O), string(O).
run(flag, L) :- flag_uncertain(L, S), is_list(S).
run(seg, L) :- segments(L, S), is_list(S).
