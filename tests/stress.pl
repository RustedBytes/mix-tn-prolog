:- encoding(utf8).
/*  Stress test on labelled code-switched lines (tests/stress_gen.py).

    For a line of clauses c1 (lang l1), c2 (l2), ... the mixed library must
    give what each clause gives alone in its own language:
      TN    normalize(c1 c2 ...)        = normalize(l1, c1) normalize(l2, c2) ...
      ITN   denormalize(that)           = denormalize(l1, ...) ...
      ASR   denormalize_asr(lowercase, no punctuation) the same way
      LANG  the segments' languages     = l1, l2, ... (a clause may merge with a
                                          neighbour of the same language)
    swipl tests/stress.pl < stress.tsv [verbose]
*/
:- use_module('../mixtn').
:- initialization(main, main).

main :-
    current_prolog_flag(argv, Argv),
    set_stream(user_input, encoding(utf8)), set_stream(user_output, encoding(utf8)),
    read_string(user_input, _, S), split_string(S, "\n", "", Ls0), exclude(==(""), Ls0, Ls),
    foldl(check(Argv), Ls, c(0, 0, 0, 0, 0), c(N, Lg, Tn, It, As)),
    format("lines ~d~nlanguages right ~d/~d~nTN as each language alone ~d/~d~nITN ~d/~d~nASR ~d/~d~n",
           [N, Lg, N, Tn, N, It, N, As, N]),
    aggregate_all(count, clause_seen(_, _), CN), aggregate_all(count, clause_seen(_, ok), CO),
    format("clauses identified on their own ~d/~d~n", [CO, CN]),
    aggregate_all(count, clear_line(_), CL), aggregate_all(count, clear_line(ok), CLO),
    format("lines whose every clause is identifiable on its own: languages right ~d/~d~n", [CLO, CL]),
    ( memberchk(unidentified, Argv) -> unidentified ; true ),
    forall(member(X, [uk, ru, tr, en, pl]),
           ( aggregate_all(count, own_rt(X, _, _, _), On), aggregate_all(count, own_rt(X, ok, _, _), Oo),
             aggregate_all(count, own_asr_rt(X, ok, _, _), Ao),
             format("~w alone: ITN(TN) ~d/~d, ASR ~d/~d~n", [X, Oo, On, Ao, On]) )),
    ( memberchk(own, Argv) -> forall(own_rt(X1, no, P1, B1), format("RT ~w: ~s~n   -> ~s~n", [X1, P1, B1])),
                              forall(own_asr_rt(X2, no, P2, B2), format("ASR ~w: ~s~n   -> ~s~n", [X2, P2, B2])) ; true ).

:- dynamic own_rt/4, own_asr_rt/4.
%  Each clause by its own library: does ITN(TN(c)) give c back, and does the
%  ASR form (lowercase, no punctuation) of TN(c) give c back (compared
%  lowercase, without punctuation)?
own_roundtrip(Lg-P, E) :-
    ( own_rt(Lg, _, P, _) -> true
    ; denormalize([languages=[Lg]], E, B), ( B == P -> R = ok ; R = no ), assertz(own_rt(Lg, R, P, B)),
      asr_form(E, AS), denormalize_asr([languages=[Lg]], AS, BA), asr_form(BA, K1), asr_form(P, K2),
      ( K1 == K2 -> RA = ok ; RA = no ), assertz(own_asr_rt(Lg, RA, P, BA)) ).

:- dynamic clause_seen/2, clear_line/1.
%  Can the clause's language be told on its own (one stretch, the right
%  language, with evidence: not only the default)?
identifiable(Lg-P) :-
    segments(P, Segs),
    ( Segs = [seg(Lg, _, _, _, true)] -> assertz(clause_seen(P, ok)) ; assertz(clause_seen(P, no)), fail ).

check(Argv, Line, c(N0, L0, T0, I0, A0), c(N, L, T, I, A)) :-
    N is N0 + 1,
    split_string(Line, "\t", "", Fs), pieces(Fs, Ps),
    findall(P, member(_-P, Ps), Texts), atomic_list_concat(Texts, ' ', TA), atom_string(TA, Text),
    % languages
    segments(Text, Segs), findall(Lg, member(seg(Lg, _, _, _, _), Segs), Got),
    findall(Lg, member(Lg-_, Ps), Want0), collapse(Want0, Want),
    ( Got == Want -> L is L0 + 1 ; L = L0, report(lang, Text, Want, Got, Segs) ),
    (   forall(member(Pc, Ps), identifiable(Pc)) -> ( Got == Want -> assertz(clear_line(ok)) ; assertz(clear_line(no)), format("CLEAR-LINE MISS~n") )
    ;   true
    ),
    % TN
    normalize(Text, M),
    maplist(own_tn, Ps, Es), join(Es, E), maplist(own_roundtrip, Ps, Es),
    ( M == E -> T is T0 + 1 ; T = T0, report(tn, Text, E, M, Segs) ),
    % ITN of the expected spoken text
    denormalize(E, MI),
    maplist(own_itn, Ps, Es, Is), join(Is, EI),
    ( MI == EI -> I is I0 + 1 ; I = I0, report(itn, E, EI, MI, []) ),
    % ASR: lowercase, no punctuation
    maplist(asr_form, Es, As0), join(As0, AT),
    denormalize_asr(AT, MA),
    maplist(own_asr, Ps, As0, EAs), join(EAs, EA),
    ( MA == EA -> A is A0 + 1 ; A = A0, report(asr, AT, EA, MA, []) ),
    ( memberchk(verbose, Argv) -> format("~s~n  ~s~n", [Text, M]) ; true ).

pieces([L, C], [Lg-C]) :- !, atom_string(Lg, L).
pieces([L, C, Sep|R], [Lg-P|Ps]) :- atom_string(Lg, L), split_string(Sep, "", " ", [S0]),
    ( sub_string(Sep, 0, 1, _, " ") -> string_concat(" ", S0, S) ; S = S0 ), string_concat(C, S, P), pieces(R, Ps).
collapse([], []).
collapse([X, X|T], R) :- !, collapse([X|T], R).
collapse([X|T], [X|R]) :- collapse(T, R).
join(Ss, S) :- atomic_list_concat(Ss, ' ', A), atom_string(A, S).

own_tn(Lg-P, E) :- normalize([languages=[Lg]], P, E).
own_itn(Lg-_, E, I) :- denormalize([languages=[Lg]], E, I).
own_asr(Lg-_, S, A) :- denormalize_asr([languages=[Lg]], S, A).

%  Spoken text as a recognizer gives it: lowercase, no punctuation.
asr_form(E, A) :-
    string_lower(E, L), string_chars(L, Cs),
    exclude([C]>>memberchk(C, ['.', ',', '!', '?', ':', ';', '—', '"']), Cs, Cs1),
    string_chars(S, Cs1), normalize_space(string(A), S).

report(Kind, In, Want, Got, Segs) :-
    format("~w: ~s~n  want ~w~n  got  ~w~n", [Kind, In, Want, Got]),
    forall(member(seg(Lg, _, _, T, Ev), Segs), format("    [~w~w] ~s~n", [Lg, Ev, T])).

%  swipl -g "consult('tests/stress.pl')" ... : the clauses that are not identifiable, for tuning.
unidentified :- forall(clause_seen(P, no), format("~s~n", [P])).
