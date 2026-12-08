%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(pl_itn, [ pl_itn/3 ]).
:- use_module(lib/pl_chars).
:- use_module(lib/pl_numbers).
:- use_module(lib/pl_lexicon).
:- use_module(pl_tn).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  Polish inverse normalization: spoken words -> written text.

    pl_itn(+Options, +Chars, -Chars). Options: asr, fillers(drop),
    punctuate(true), asr_vocabulary(Words).

    Generators propose written forms for the next words, longest first; a
    proposal is taken when TN reads it back as the same words, compared
    leniently: number words by value (any case or gender), ordinals by value,
    other words by their stem ("pięciu kilometrów" = "pięć kilometrów"). ASR
    proposals ("wpół do trzeciej", "za kwadrans piąta", "półtorej godziny",
    digit by digit numbers) are taken as they are.

    Single numbers below ten stay words unless a counted noun or unit
    follows: "jeden z nich", "trzy razy" -> "3 razy".
*/

pl_itn(Opts, In0, Out) :-
    pl_clean_input(In0, In),
    ( memberchk(asr, Opts) -> Mode = m(asr, Opts) ; Mode = m(strict, Opts) ),
    itn_items(In, Items0),
    ( memberchk(fillers(drop), Opts) -> drop_fillers(Items0, Items1) ; Items1 = Items0 ),
    ( Mode = m(asr, _), memberchk(asr_vocabulary(V), Opts) -> vocab_keys(V, VK), repair(Items1, VK, Items) ; Items = Items1 ),
    itn_go(Mode, [], Items, Parts),
    append(Parts, Out1), dedot(Out1, Out0),
    ( memberchk(punctuate(true), Opts) -> punctuate(Out0, Out) ; Out = Out0 ).

%  "w latach 90." before the sentence's own full stop: one dot.
dedot([], []).
dedot([('.'), ('.'), ('.')|Cs], [('.'), ('.'), ('.')|Os]) :- !, dedot(Cs, Os).
dedot([('.'), ('.')|Cs], Os) :- !, dedot([('.')|Cs], Os).
dedot([C|Cs], [C|Os]) :- dedot(Cs, Os).

% ---- items -----------------------------------------------------------------------------

itn_items([], []).
itn_items([C|Cs], [I|Is]) :-
    (   word_char(C, Cs)
    ->  itn_word([C|Cs], W, Rest), pl_fold(W, K), I = w(W, K)
    ;   itn_sep([C|Cs], S, Rest), I = sep(S)
    ),
    itn_items(Rest, Is).
word_char(C, _) :- pl_letter(C), !.
word_char(C, _) :- pl_digit(C), !.
word_char(C, [N|_]) :- memberchk(C, "$€-−+"), ( pl_digit(N) ; pl_letter(N) ), !.
itn_word([C|Cs], [C|W], Rest) :- ( pl_letter(C) ; pl_digit(C) ; memberchk(C, "$€-−+%°²³") ), !, itn_word_more(Cs, W, Rest).
itn_word_more([C|Cs], [C|W], Rest) :- ( pl_letter(C) ; pl_digit(C) ; memberchk(C, "%°²³") ), !, itn_word_more(Cs, W, Rest).
itn_word_more([S, C|Cs], [S, C|W], Rest) :-
    memberchk(S, ".,:/-'’"), ( pl_letter(C) ; pl_digit(C) ), !, itn_word_more(Cs, W, Rest).
itn_word_more(Cs, [], Cs).
itn_sep([C|Cs], [C|S], Rest) :- ( Cs = [N|R1], \+ word_char(N, R1) -> itn_sep(Cs, S, Rest) ; S = [], Rest = Cs ).
spaces([C]) :- pl_space(C).
spaces([C|Cs]) :- pl_space(C), spaces(Cs).

drop_fillers([], []).
drop_fillers([w(_, K)|Is], Out) :- pl_filler(K), !,
    ( Is = [sep(S)|Is1], spaces(S) -> drop_fillers(Is1, Out) ; Is = [sep([(','), ' '])|Is1] -> drop_fillers(Is1, Out) ; drop_fillers(Is, Out) ).
drop_fillers([I|Is], [I|Os]) :- drop_fillers(Is, Os).

% ---- the walk ----------------------------------------------------------------------------

itn_go(_, _, [], []).
itn_go(Mode, Prev, [sep(S)|Is], [S|Ps]) :- !, itn_go(Mode, Prev, Is, Ps).
itn_go(Mode, Prev, Is, [Out|Ps]) :-
    run(Is, Ks),
    cands(Mode, Prev, Ks, Cands),
    (   member(c(Len, W0, Kind), Cands), length(Span, Len), append(Span, _, Ks),
        next_key(Is, Len, Next), accept(Kind, Prev, Span, Next, W0)
    ->  Is = [w(O1, _)|_], keep_case(O1, W0, Out)
    ;   Is = [w(O, _)|_], Len = 1, Out = O
    ),
    drop(Len, Is, Rest),
    length(Used, Len), append(Used, _, Ks), reverse(Used, UR), append(UR, Prev, Prev1),
    itn_go(Mode, Prev1, Rest, Ps).

keep_case([C|_], [L|Ws], [U|Ws]) :- pl_upper_letter(C), pl_lower_letter(L), !, pl_upper_char(L, U).
keep_case(_, W, W).

run([w(_, K)|Is], [K|Ks]) :-
    ( Is = [sep(S), w(_, _)|_], spaces(S) -> Is = [_|Is1], run(Is1, Ks) ; Ks = [] ).
drop(0, Is, Is) :- !.
drop(1, [w(_, _)|Is], Is) :- !.
drop(N, [w(_, _), sep(_)|Is], Rest) :- N1 is N - 1, drop(N1, Is, Rest).
next_key(Is, Len, Next) :-
    drop(Len, Is, Rest), ( Rest = [sep(S), w(_, K)|_], spaces(S) -> Next = K ; Next = none ).

accept(t, _, _, _, _) :- !.
accept(c, Prev, Span, Next, W) :- readback(Prev, Span, Next, W).

%  TN of [previous word] + proposal + [next word] reads like the spoken words.
readback(Prev, Span, Next, W) :-
    ( Prev = [P|_], P \== [], \+ pl_all_digits(P) -> Pre = [P] ; Pre = [] ),
    ( Next == none -> Post = [] ; Post = [Next] ),
    append([Pre, Span, Post], Want0), expand_digits(Want0, Want),
    ( Pre = [P1] -> append(P1, " ", PS) ; PS = [] ),
    ( Post = [N1] -> append(" ", N1, NS) ; NS = [] ),
    append([PS, W, NS], In),
    member(O, [[], [date_case=nom], [range_style=compact]]),
    catch(pl_normalize(O, In, Spoken), _, fail),
    words(Spoken, Got), like_all(Got, Want), !.

%  Digits the recognizer wrote ("5 tysięcy") compare as number words.
expand_digits([], []).
expand_digits([D|Ws], Out) :- pl_all_digits(D), length(D, L), L =< 6, number_chars(N, D), !,
    pl_card_words(N, m, nom, NW), expand_digits(Ws, O1), append(NW, O1, Out).
expand_digits([W|Ws], [W|Os]) :- expand_digits(Ws, Os).

words(Cs, Ws) :- pl_split_spaces(Cs, Ws0), keys(Ws0, Ws).
keys([], []).
keys([W|Ws], Ks) :- pl_fold(W, K0), strip(K0, K), ( K == [] -> Ks = Ks1 ; Ks = [K|Ks1] ), keys(Ws, Ks1).
strip(K0, K) :- strip_f(K0, K1), reverse(K1, R1), strip_f(R1, R2), reverse(R2, K).
strip_f([C|Cs], K) :- memberchk(C, ".,;:!?\"„”“«»()—"), !, strip_f(Cs, K).
strip_f(Cs, Cs).

like_all([], []).
like_all([A|As], [B|Bs]) :- like(A, B), like_all(As, Bs).
like(A, A) :- !.
like(A, B) :- pl_num_word(A, V, K), !, pl_num_word(B, V, K).
like(A, B) :- ord_value(A, V), !, ord_value(B, V).
like(A, B) :- \+ pl_num_word(B, _, _), \+ ord_value(B, _),
    common_prefix(A, B, N), length(A, LA), length(B, LB), M is max(3, min(LA, LB) - 3), N >= M.
ord_value(W, V) :- phrase(pl_ordinal(V, _, _), [W]), !.
common_prefix([X|Xs], [X|Ys], N) :- !, common_prefix(Xs, Ys, N0), N is N0 + 1.
common_prefix(_, _, 0).

cands(m(strict, _), [P|_], _, []) :- memberchk(P, ["pół", "półtora", "półtorej", "wpół"]), !.
cands(Mode, Prev, Ks, Cands) :-
    findall(L-c(L, W, K), ( cand(Mode, Prev, Ks, L, W, K), L >= 1 ), Ps0),
    neg(Ps0, N0), keysort(N0, N1), neg(N1, Ps), findall(C, member(_-C, Ps), Cands).
neg([], []).
neg([K-V|T], [K1-V|T1]) :- K1 is -K, neg(T, T1).

len(Ks, Rest, L) :- length(Ks, A), length(Rest, B), L is A - B.

% ---- quantities --------------------------------------------------------------------------

%  qty(Ks, Written, Kind, Rest): Kind = int(N) | dec | scaled(N)
qty(Ks, Q, dec, Rest) :-                                  % "dwa przecinek pięć", "trzy przecinek zero pięć"
    card(Ks, I, ["przecinek"|R1]), frac_digits(R1, Ds, Rest), Ds \== [],
    number_chars(I, IC), append(IC, [(',')|Ds], Q).
qty(Ks, Q, Kind, Rest) :-
    card(Ks, N, Rest), \+ Rest = ["przecinek"|_],
    int_written(Ks, Rest, N, Q, Kind).
qty([D|Rest], D, int(N), Rest) :- pl_all_digits(D), number_chars(N, D).
qty([D|Rest], D, dec, Rest) :- append(A, [(',')|B], D), pl_all_digits(A), pl_all_digits(B).

frac_digits(Ks, Ds, Rest) :- card(Ks, V, Rest), V >= 10, V =< 99, number_chars(V, Ds).
frac_digits(Ks, Ds, Rest) :- digit_words(Ks, Ds, Rest).

%  A cardinal at the front, longest first (all prefixes that parse).
card(Ks, N, Rest) :-
    findall(RL-s(N0, R0), ( prefix(Ks, 12, Pre, R0), phrase(pl_cardinal(N0), Pre), length(R0, RL) ), L0),
    keysort(L0, L1), member(_-s(N, Rest), L1).
card([D|Rest], N, Rest) :- pl_all_digits(D), number_chars(N, D).
card([D, S|Rest], N, Rest) :-                             % ASR: "5 tysięcy"
    pl_all_digits(D), number_chars(K, D), K < 1000, pl_num_word(S, Sc, scale), N is K * Sc.
prefix(Ks, Max, [W|Pre], Rest) :-
    Max > 0, Ks = [W|Ks1], pl_num_word(W, _, _),
    M1 is Max - 1, ( Pre = [], Rest = Ks1 ; prefix(Ks1, M1, Pre, Rest) ).

digit_words([K|Ks], [D|Ds], Rest) :-
    pl_num_word(K, V, Kind), memberchk(Kind, [unit, zero]), V =< 9, \+ collective(K), number_chars(V, [D]),
    ( digit_words(Ks, Ds, Rest) -> true ; Ds = [], Rest = Ks ).
collective(K) :- memberchk(K, ["dwoje", "troje", "czworo", "pięcioro", "sześcioro", "siedmioro", "ośmioro", "dziewięcioro"]).

%  "dwa miliony" -> "2 mln"; 10 000 and more with spaces.
int_written(Ks, Rest, N, Q, Kind) :-
    append(Span, Rest, Ks), last(Span, LastW),
    (   pl_num_word(LastW, S, scale), S >= 1000000, N mod S =:= 0, K is N // S, K < 1000
    ->  number_chars(K, KC), scale_abbr(S, SA), append([KC, " ", SA], Q), Kind = scaled(N)
    ;   number_chars(N, NC), ( N >= 10000 -> pl_group_digits(NC, Q) ; Q = NC ), Kind = int(N)
    ).
scale_abbr(1000000, "mln"). scale_abbr(1000000000, "mld"). scale_abbr(1000000000000, "bln").

% ---- generators ------------------------------------------------------------------------------

cand(m(asr, _), Prev, Ks, L, W, t) :- asr_cand(Prev, Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_phone(Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_date(Ks, L, W).
cand(_, Prev, Ks, L, W, c) :- g_time(Prev, Ks, L, W).
cand(_, Prev, Ks, L, W, c) :- g_score(Prev, Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_money(Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_unit(Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_year(Ks, L, W).
cand(_, Prev, Ks, L, W, c) :- g_decade(Prev, Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_ordinal(Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_fraction(Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_math(Ks, L, W).
cand(_, Prev, Ks, L, W, c) :- g_signed(Prev, Ks, L, W).
cand(_, Prev, Ks, L, W, c) :- g_range(Prev, Ks, L, W).
cand(_, Prev, Ks, L, W, c) :- g_plain(Prev, Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_acronym(Ks, L, W).

%  Plain numbers, with the ambiguity policy.
g_plain(Prev, Ks, L, W) :-
    qty(Ks, W, Kind, Rest), len(Ks, Rest, L),
    \+ ( L =:= 1, Ks = [K|_], pl_all_digits(K) ),
    ( Kind == dec -> true ; plain_ok(Prev, Ks, L, Rest) ).
plain_ok(_, _, L, _) :- L >= 2, !.
plain_ok(Prev, [W|_], 1, Rest) :-
    pl_num_word(W, V, _),
    (   V =:= 1 -> fail
    ;   V < 10 -> ( counted(Rest) -> true ; context(Prev) )
    ;   true
    ).
counted([N|_]) :- ( pl_counter(N) -> true ; unit_word(N, _, _) -> true ; pl_month(_, _, N) -> true ; pl_mp_noun(N) -> true ; pl_collective_noun(N) ).
context([P|_]) :- memberchk(P, ["numer", "nr", "strona", "stronie", "stronę", "strony", "dom", "mieszkanie", "pokój",
    "sala", "sali", "rozdział", "punkt", "artykuł", "klasa", "autobus", "autobusem", "tramwaj", "tramwajem", "linia",
    "linii", "peron", "peronu", "minus", "plus", "około", "ok", "wynik", "wynosi", "wyniósł", "wyniosła", "równa"]).

%  "od pięciu do siedmiu kilogramów" -> "od 5 do 7 kg"
g_range(["od"|_], Ks, L, W) :-
    card(Ks, A, ["do"|R1]), number_chars(A, AC),
    (   g_unit(R1, L1, BW) -> true
    ;   g_money(R1, L1, BW) -> true
    ;   qty(R1, BW, _, R2), len(R1, R2, L1)
    ),
    append([AC, " do ", BW], W), len(Ks, R1, L0), L is L0 + L1.

% ---- phones: "plus czterdzieści osiem sto dwadzieścia trzy czterysta pięćdziesiąt sześć ..." -----

g_phone(["plus", A|K0], L, W) :-
    card([A|K0], C, K1), C >= 1, C =< 999, number_chars(C, CC),
    groups([3, 3, 3], K1, Gs, Rest), Gs = [G1, G2, G3],
    append(["+", CC, " ", G1, " ", G2, " ", G3], W), len(["plus", A|K0], Rest, L).
groups([], Rest, [], Rest).
groups([N|Ns], Ks, [G|Gs], Rest) :- group(N, Ks, G, R1), groups(Ns, R1, Gs, Rest).
group(N, ["zero"|Ks], ['0'|G], Rest) :- N > 1, N1 is N - 1, group(N1, Ks, G, Rest).
group(N, Ks, G, Rest) :- card(Ks, V, Rest), number_chars(V, G), length(G, N).

% ---- dates: "piętnastego marca dwa tysiące dwudziestego czwartego roku" -> "15 marca 2024 roku" ------

g_date(Ks, L, W) :-
    phrase(pl_ordinal(D, m, _), Ks, [MW|R1]), D >= 1, D =< 31, pl_month(_, _, MW),
    number_chars(D, DC),
    (   phrase(pl_ordinal(Y, m, gen), R1, R2), Y >= 1000
    ->  number_chars(Y, YC),
        ( R2 = ["roku"|Rest] -> append([DC, " ", MW, " ", YC, " roku"], W) ; Rest = R2, append([DC, " ", MW, " ", YC], W) )
    ;   Rest = R1, append([DC, " ", MW], W)
    ),
    len(Ks, Rest, L).
g_date(Ks, L, W) :-                                        % "pierwszego do piętnastego maja"
    phrase(pl_ordinal(D, m, _), Ks, [P|R1]), memberchk(P, ["do", "i"]), D >= 1, D =< 31,
    phrase(pl_ordinal(D2, m, _), R1, [MW|Rest]), D2 >= 1, D2 =< 31, pl_month(_, _, MW),
    number_chars(D, DC), number_chars(D2, D2C),
    append([DC, " ", P, " ", D2C, " ", MW], W), len(Ks, Rest, L).

%  Years: "w dwa tysiące dwudziestym czwartym roku" -> "w 2024 roku"
g_year(Ks, L, W) :-
    phrase(pl_ordinal(Y, m, _), Ks, [GW|Rest]), Y >= 1000, Y =< 2200,
    memberchk(GW, ["rok", "roku", "rokiem", "rokowi"]),
    number_chars(Y, YC), append([YC, " ", GW], W), len(Ks, Rest, L).

%  "w latach dziewięćdziesiątych" -> "w latach 90."
g_decade([P|_], Ks, L, W) :-
    memberchk(P, ["lata", "lat", "latach", "latami", "latom"]),
    phrase(pl_ordinal(N, pl, _), Ks, Rest), N mod 10 =:= 0, ( N < 100 ; N >= 1000 ),
    number_chars(N, NC), append(NC, ".", W), len(Ks, Rest, L).

% ---- times: "o czternastej trzydzieści" -> "o 14:30" ------------------------------------------------

g_time(Prev, Ks, L, W) :-
    Prev = [P|_], memberchk(P, ["o", "od", "do", "po", "przed", "około", "między", "na", "za", "godzina", "godzinie", "godz", "i"]),
    phrase(pl_ordinal(H, f, _), Ks, R1), H >= 1, H =< 24,
    (   minutes(R1, MC, Rest) -> true
    ;   ( memberchk(P, ["o", "godzina", "godzinie", "godz"]) -> true
        ; memberchk(P, ["po", "przed", "od", "do", "około"]), H >= 13 ),      % "po szesnastej": no other reading
        MC = "00", Rest = R1,
        \+ ( Rest = [N|_], ( pl_counter(N) ; unit_word(N, _, _) ) )
    ),
    \+ ( Rest = [N2|_], pl_counter(N2) ),
    number_chars(H, HC), append([HC, ":", MC], W), len(Ks, Rest, L).
%  "od ósmej do szesnastej" -> "od 8:00 do 16:00"
g_time(["od"|_], Ks, L, W) :-
    phrase(pl_ordinal(H1, f, gen), Ks, R0), H1 >= 1, H1 =< 24, ( minutes(R0, M1, ["do"|R1]) -> true ; M1 = "00", R0 = ["do"|R1] ),
    phrase(pl_ordinal(H2, f, gen), R1, R2), H2 >= 1, H2 =< 24, ( minutes(R2, M2, Rest) -> true ; M2 = "00", Rest = R2 ),
    number_chars(H1, C1), number_chars(H2, C2), append([C1, ":", M1, " do ", C2, ":", M2], W), len(Ks, Rest, L).
minutes(["zero", "zero"|R], "00", R).
minutes(["zero"|Ks], ['0', D], R) :- card(Ks, M, R), M >= 1, M =< 9, number_chars(M, [D]).
minutes(Ks, MC, R) :- card(Ks, M, R), M >= 10, M =< 59, number_chars(M, MC).

%  "wynik trzy do jednego" -> "wynik 3:1"
g_score([P|_], Ks, L, W) :-
    memberchk(P, ["wynik", "wynikiem", "wyniku", "stosunku", "stosunek", "rezultat", "rezultatem"]),
    card(Ks, A, ["do"|R1]), A < 100, card(R1, B, Rest), B < 100,
    number_chars(A, AC), number_chars(B, BC), append([AC, ":", BC], W), len(Ks, Rest, L).

% ---- money: "sto złotych" -> "100 zł", "dwanaście złotych pięćdziesiąt groszy" -> "12,50 zł" -------

g_money(Ks, L, W) :-
    qty(Ks, Q, Kind, [CW|R1]), money_word(CW, Cur),
    (   Kind = int(_), card(R1, K, [KW|Rest]), K >= 1, K =< 99,
        ( Cur == pln -> append("grosz", _, KW) ; append("cent", _, KW) )
    ->  ( K < 10 -> KC = ['0'|KC0], number_chars(K, KC0) ; number_chars(K, KC) ), append([Q, ",", KC], Q2)
    ;   Rest = R1, Q2 = Q
    ),
    money_written(Cur, Q2, W), len(Ks, Rest, L).
g_money(Ks, L, W) :-                                       % "pięćdziesiąt groszy" -> "50 gr"
    card(Ks, K, [KW|Rest]), K >= 1, append("grosz", _, KW), number_chars(K, KC), append(KC, " gr", W), len(Ks, Rest, L).
money_word(W, pln) :- append("złot", _, W), !.
money_word(W, usd) :- append("dolar", _, W), !.
money_word("euro", eur).
money_word(W, gbp) :- append("funt", _, W), !.
money_written(pln, Q, W) :- append(Q, " zł", W).
money_written(usd, Q, W) :- append("$", Q, W).
money_written(eur, Q, W) :- append("€", Q, W).
money_written(gbp, Q, W) :- append("£", Q, W).

% ---- units: "pięć kilometrów" -> "5 km", "dziesięć procent" -> "10%" ------------------------------------

g_unit(Ks0, L, W) :-
    ( Ks0 = [S|Ks], memberchk(S-SC, ["minus"-"-", "plus"-"+"]) -> Sign = SC ; Ks = Ks0, Sign = [] ),
    qty(Ks, Q0, _, R1), unit_spoken(R1, Wr, Rest),
    ( Sign == [] -> true ; Wr = ['°'|_] ),
    append(Sign, Q0, Q),
    (   Wr = ['%'|_] -> append(Q, Wr, W)
    ;   Wr = ['°'|_] -> append(Q, Wr, W)
    ;   append([Q, " ", Wr], W)
    ),
    len(Ks0, Rest, L).

%  A unit spoken after a number (any case): its written form; time units stay words.
unit_spoken([N, A|Rest], Wr, Rest) :-
    append("kwadratow", _, A), unit_word(N, U, _), memberchk(U-Wr, ["m"-"m²", "km"-"km²", "cm"-"cm²"]), !.
unit_spoken([N, A|Rest], Wr, Rest) :-
    append("sześcienn", _, A), unit_word(N, U, _), memberchk(U-Wr, ["m"-"m³", "cm"-"cm³"]), !.
unit_spoken([N, "celsjusza"|Rest], "°C", Rest) :- unit_word(N, "°", _), !.
unit_spoken([N, "na", "godzinę"|Rest], Wr, Rest) :- unit_word(N, U, _), memberchk(U-Wr, ["km"-"km/h"]), !.
unit_spoken([N, "na", "sekundę"|Rest], Wr, Rest) :- unit_word(N, U, _), memberchk(U-Wr, ["m"-"m/s"]), !.
unit_spoken([N|Rest], Wr, Rest) :- unit_word(N, Wr, _), \+ time_unit(Wr).
time_unit(U) :- memberchk(U, ["h", "min", "s", "ms"]).

%  unit_word(+SpokenForm, -Written, -Unit): every case form of every unit noun.
unit_word(W, Wr, U) :-
    W = [F|_], unit_written(Wr), pl_unit(Wr, U), U = u(NC, _, none, []),
    pl_paradigm(NC, p(Sg, Pl)), Sg = [N1|_], N1 = [F|_],
    ( member(X, Sg) ; member(X, Pl) ), X == W, !.
unit_written(W) :- member(W, ["km", "m", "cm", "mm", "kg", "g", "mg", "t", "l", "ml", "%", "°", "ha",
    "h", "min", "s", "KB", "MB", "GB", "TB", "kW", "MW", "W", "V", "Hz", "kHz", "MHz", "GHz", "dB", "hPa"]).

% ---- ordinals: "dwudziestym pierwszym wieku" -> "XXI wieku", "trzecim piętrze" -> "3. piętrze" -------------

g_ordinal(Ks, L, W) :-
    phrase(pl_ordinal(N, _, _), Ks, Rest), len(Ks, Rest, L),
    Rest = [NW|_],
    (   append("wiek", _, NW) -> roman(N, W)
    ;   N < 1000, ord_noun(NW),
        number_chars(N, NC), append(NC, ".", W)
    ).
ord_noun(W) :- member(S, ["piętr", "klas", "miejsc", "roczni", "rund", "etap", "edycj", "kadencj", "sezon", "odcin",
    "tom", "rozdzia", "częś", "lini", "pozycj", "stopni", "kwarta", "półroc"]), append(S, _, W), !.
roman(N, R) :-
    member(V-S, [1000-"M", 900-"CM", 500-"D", 400-"CD", 100-"C", 90-"XC", 50-"L", 40-"XL",
                 10-"X", 9-"IX", 5-"V", 4-"IV", 1-"I"]),
    N >= V, !, N1 is N - V, ( N1 =:= 0 -> R = S ; roman(N1, R1), append(S, R1, R) ).

% ---- fractions and arithmetic -------------------------------------------------------------------------------

g_fraction(Ks, L, W) :-                                    % "trzy czwarte" -> "3/4"
    card(Ks, A, [DW|Rest]), A >= 1, phrase(pl_ordinal(B, GN, _), [DW]), memberchk(GN, [f, pl]), B >= 2, B > A,
    number_chars(A, AC), number_chars(B, BC), append([AC, "/", BC], W), len(Ks, Rest, L).
g_math(Ks, L, W) :-
    card(Ks, A, [OpW|R1]), memberchk(OpW-Op, ["plus"-"+", "minus"-"-", "razy"-"×", "podzielić"-"/"]),
    ( OpW == "podzielić" -> R1 = ["przez"|R2] ; R2 = R1 ),
    card(R2, B, R3),
    number_chars(A, AC), number_chars(B, BC), append([AC, " ", Op, " ", BC], W0),
    ( R3 = ["równa", "się"|R4], card(R4, C, Rest) -> number_chars(C, CC), append([W0, " = ", CC], W) ; W = W0, Rest = R3 ),
    len(Ks, Rest, L).
g_signed(Prev, [S|Ks], L, W) :-
    memberchk(S-SC, ["minus"-('-'), "plus"-('+')]),
    \+ ( Prev = [P|_], ( pl_num_word(P, _, _) ; pl_all_digits(P) ) ),
    qty(Ks, Q, _, Rest), W = [SC|Q], len([S|Ks], Rest, L).

% ---- acronyms: "pe ka pe" -> "PKP", "zus" -> "ZUS" -------------------------------------------------------------

g_acronym(Ks, L, W) :-
    letters(Ks, W, Rest), W = [_, _|_], pl_known_acronym(W), len(Ks, Rest, L).
g_acronym([K|_], 1, W) :- pl_word_acronym(W, S), pl_fold(S, K), \+ memberchk(' ', S).
letters([K|Ks], [C|Cs], Rest) :-
    pl_letter_name(C, K),
    ( Ks = [_|_], letters(Ks, Cs, Rest) ; Cs = [], Rest = Ks ).

% ---------------------------------------------------------------------------------------------------------------
% ASR proposals
% ---------------------------------------------------------------------------------------------------------------

asr_cand(_, Ks, L, W) :- clock(Ks, L, W).
asr_cand(_, Ks, L, W) :- half(Ks, L, W).
asr_cand(_, Ks, L, W) :- digit_run(Ks, L, W).

%  "wpół do trzeciej" -> "2:30"; "za kwadrans piąta" -> "4:45"; "kwadrans po drugiej" -> "2:15";
%  "dwadzieścia po trzeciej" -> "3:20"; "za dziesięć piąta" -> "4:50"
clock(Ks, L, W) :- clock_(Ks, H, M, Rest), hm(H, M, W), len(Ks, Rest, L).
clock_(["wpół", "do", OW|Rest], H, 30, Rest) :- hour_ord(OW, H1), ( H1 =:= 1 -> H = 12 ; H is H1 - 1 ).
clock_(["kwadrans", "po", OW|Rest], H, 15, Rest) :- hour_ord(OW, H).
clock_(["za", MW|R1], H, M, Rest) :-
    ( MW == "kwadrans" -> M1 = 15, R2 = R1 ; card([MW|R1], M1, R2), M1 >= 1, M1 =< 30 ),
    ( R2 = [MU|R3], append("minut", _, MU) -> true ; R3 = R2 ),
    R3 = [OW|Rest], hour_ord(OW, H1), M is 60 - M1, ( H1 =:= 1 -> H = 12 ; H is H1 - 1 ).
clock_(Ks, H, M, Rest) :-
    card(Ks, M, R1), M >= 1, M =< 29, ( R1 = [MU|R2], append("minut", _, MU) -> true ; R2 = R1 ),
    R2 = ["po", OW|Rest], hour_ord(OW, H).
hour_ord(W, H) :- phrase(pl_ordinal(H, f, _), [W]), H >= 1, H =< 24.
hm(H, M, W) :- number_chars(H, HC), ( M < 10 -> MC = ['0'|MC0], number_chars(M, MC0) ; number_chars(M, MC) ), append([HC, ":", MC], W).

%  "półtora" / "półtorej" -> "1,5", "dwa i pół" -> "2,5", "półtora miliona" -> "1,5 mln",
%  "dwa i pół tysiąca złotych" -> "2500 zł", "półtorej godziny" -> "1,5 godziny"
half(Ks, L, W) :-
    (   Ks = [P|R1], memberchk(P, ["półtora", "półtorej"]) -> Q0 = "1,5", I = 1
    ;   card(Ks, I, ["i", "pół"|R1]), number_chars(I, IC), append(IC, ",5", Q0)
    ),
    (   R1 = [S|Rest], pl_num_word(S, Sc, scale)
    ->  (   Sc =:= 1000 -> N is I * 1000 + 500, number_chars(N, Q1), money_tail(Rest, Q1, W, Rest2)
        ;   scale_abbr(Sc, SA), append([Q0, " ", SA], Q1), money_tail(Rest, Q1, W, Rest2)
        )
    ;   unit_spoken(R1, Wr, Rest2) -> ( Wr = ['%'|_] -> append(Q0, Wr, W) ; append([Q0, " ", Wr], W) )
    ;   money_tail(R1, Q0, W, Rest2)
    ),
    len(Ks, Rest2, L).
money_tail([CW|Rest], Q, W, Rest) :- money_word(CW, Cur), !, money_written(Cur, Q, W).
money_tail(Rest, Q, Q, Rest).

%  Digit by digit (7 or more): "pięć zero jeden dwa ..." -> "5012..."
digit_run(Ks, L, W) :- digit_words(Ks, W, Rest), length(W, N), N >= 7, len(Ks, Rest, L).

% ---- ASR repair and punctuation -------------------------------------------------------------------------------

vocab_keys([], []).
vocab_keys([W|Ws], [K-W|Ks]) :- pl_fold(W, K), vocab_keys(Ws, Ks).
repair([], _, []).
repair([w(O, K)|Is], V, [w(O1, K1)|Os]) :- !,
    (   memberchk(K-O1, V) -> K1 = K
    ;   inflected(K, V, O1) -> K1 = K
    ;   vocab_fix(K, V, K1-O1) -> true
    ;   O1 = O, K1 = K
    ),
    repair(Is, V, Os).
repair([I|Is], V, [I|Os]) :- repair(Is, V, Os).
%  An inflected form of a vocabulary word keeps its ending, takes the word's capitals:
%  "warszawą" -> "Warszawą", "kowalskim" -> "Kowalskim" (but "kowalsky" -> "Kowalski").
inflected(K, V, O1) :-
    member(W-Wo, V), common_prefix(K, W, N0), N0 >= 3, between(3, N0, N1), N is N0 + 3 - N1,
    length(Stem, N), append(Stem, E1, K), append(Stem, E2, W), E1 \== E2, infl(E2, E1), !,
    Wo = [C|_], ( pl_upper_letter(C) -> K = [F|KR], pl_upper_char(F, U), O1 = [U|KR] ; O1 = K ).
infl([], E) :- memberchk(E, ["a", "u", "owi", "em", "ie", "e", "y", "i", "om", "ami", "ach", "ów", "owie"]).
infl("a", E) :- memberchk(E, ["y", "i", "ie", "ze", "ę", "ą", "o", "om", "ami", "ach", "e", "ce", "dze"]).
infl("i", E) :- memberchk(E, ["iego", "iemu", "im", "ą", "a", "ich", "ie", "imi"]).
infl("y", E) :- memberchk(E, ["ego", "emu", "ym", "ą", "a", "ych", "e", "ymi"]).
infl("o", E) :- memberchk(E, ["a", "u", "em", "ie", "ze"]).
infl("e", E) :- memberchk(E, ["a", "u", "em", "ie"]).
vocab_fix(K, V, Fixed) :-
    \+ memberchk(K-_, V), length(K, LK), LK >= 4, ( LK >= 8 -> Max = 2 ; Max = 1 ),
    findall(D-(W-O), ( member(W-O, V), length(W, LW), abs(LW - LK) =< Max, dist(K, W, Max, D) ), Ds),
    keysort(Ds, [D1-Fixed|More]), \+ More = [D1-_|_].

%  Damerau-Levenshtein distance, failing above Max.
dist(A, B, Max, D) :- length(B, LB), numlist_(0, LB, Row0), rows(A, 1, B, none, none, Row0, Max, D).
rows([], _, _, _, _, Row, Max, D) :- last(Row, D), D =< Max.
rows([C|Cs], I, B, PC, PP, P, Max, D) :-
    row(B, 1, C, PC, B, PP, P, [I], RR), reverse(RR, Row), min_(Row, Min), Min =< Max,
    I1 is I + 1, rows(Cs, I1, B, C, P, Row, Max, D).
row([], _, _, _, _, _, _, Acc, Acc).
row([X|Xs], J, C, PC, B, PP, P, Acc, Out) :-
    Acc = [Left|_], J1 is J - 1, nth0(J, P, Up), nth0(J1, P, Diag),
    ( X == C -> Cost = 0 ; Cost = 1 ), V0 is min(min(Up + 1, Left + 1), Diag + Cost),
    ( PP \== none, J >= 2, PC == X, J2 is J - 2, nth0(J2, B, BJ), BJ == C -> nth0(J2, PP, T), V is min(V0, T + 1) ; V = V0 ),
    J3 is J + 1, row(Xs, J3, C, PC, B, PP, P, [V|Acc], Out).
numlist_(N, M, []) :- N > M, !.
numlist_(N, M, [N|Ns]) :- N1 is N + 1, numlist_(N1, M, Ns).
min_([X|Xs], M) :- min__(Xs, X, M).
min__([], M, M).
min__([X|Xs], A, M) :- A1 is min(A, X), min__(Xs, A1, M).

punctuate(Out0, Out) :-
    pl_split_spaces(Out0, Ws), pl_join(" ", Ws, O1),
    (   O1 == [] -> Out = []
    ;   O1 = [C|Cs], ( pl_lower_letter(C) -> pl_upper_char(C, U) ; U = C ), last(O1, L),
        ( memberchk(L, ".!?…") -> End = [] ; question(Ws) -> End = "?" ; End = "." ),
        append([U|Cs], End, Out)
    ).
question(Ws0) :-
    keys(Ws0, Ws), Ws = [F|_],
    (   memberchk(F, ["czy", "kto", "co", "gdzie", "kiedy", "dlaczego", "czemu", "jak", "ile", "dokąd", "skąd",
            "który", "która", "które", "jaki", "jaka", "jakie", "czyj", "czyja", "czyje", "kogo", "komu", "kim",
            "czego", "czym", "jakim", "jaką", "którym", "którą", "ilu", "po co", "zali", "azali"]) -> true
    ;   Ws = ["po", "co"|_]
    ).
