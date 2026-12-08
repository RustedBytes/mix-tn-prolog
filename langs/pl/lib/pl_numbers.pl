%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(pl_numbers, [ pl_card_words/4, pl_ord_words/4, pl_counted/4, pl_counted/5, pl_case_index/2,
                        pl_num_word/3, pl_cardinal//1, pl_ordinal_word/4, pl_ordinal//3,
                        pl_ord_forms_suffix/3, pl_decimal_words/4, pl_digits_reading/2,
                        pl_digit_words/2, pl_compound_prefix/2, pl_roman/2, pl_group_digits/2,
                        pl_frac_words/4, pl_collective_words/3, pl_ord_end/3 ]).
:- use_module(pl_chars).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  Polish numerals.

    Cases: nom gen dat acc ins loc (the vocative is the nominative).
    Genders: m (masculine inanimate), ma (masculine animate), mp (masculine
    personal: "dwóch studentów", "pięciu studentów"), f, n. Ordinals: m f n pl.
    Forms lists are always in the order [nom, gen, dat, acc, ins, loc].
*/

pl_case_index(nom, 1). pl_case_index(gen, 2). pl_case_index(dat, 3).
pl_case_index(acc, 4). pl_case_index(ins, 5). pl_case_index(loc, 6).

pnf(Forms, Case, W) :- pl_case_index(Case, I), nth1(I, Forms, W).

%  num_forms(Value, Gender, Forms)
num_forms(0, _, ["zero", "zera", "zeru", "zero", "zerem", "zerze"]).
num_forms(1, m, ["jeden", "jednego", "jednemu", "jeden", "jednym", "jednym"]).
num_forms(1, ma, ["jeden", "jednego", "jednemu", "jednego", "jednym", "jednym"]).
num_forms(1, mp, ["jeden", "jednego", "jednemu", "jednego", "jednym", "jednym"]).
num_forms(1, f, ["jedna", "jednej", "jednej", "jedną", "jedną", "jednej"]).
num_forms(1, n, ["jedno", "jednego", "jednemu", "jedno", "jednym", "jednym"]).
num_forms(2, f, ["dwie", "dwóch", "dwóm", "dwie", "dwiema", "dwóch"]).
num_forms(2, mp, ["dwóch", "dwóch", "dwóm", "dwóch", "dwoma", "dwóch"]).
num_forms(2, G, ["dwa", "dwóch", "dwóm", "dwa", "dwoma", "dwóch"]) :- G \== f, G \== mp.
num_forms(3, G, F) :- few("trzy", "trzech", "trzem", "trzema", G, F).
num_forms(4, G, F) :- few("cztery", "czterech", "czterem", "czterema", G, F).
num_forms(V, G, F) :- many(V, N, Gn, I), many_forms(N, Gn, I, G, F).

few(N, Gn, D, I, G, F) :- ( G == mp -> F = [Gn, Gn, D, Gn, I, Gn] ; F = [N, Gn, D, N, I, Gn] ).
many_forms(N, Gn, I, G, F) :- ( G == mp -> F = [Gn, Gn, Gn, Gn, I, Gn] ; F = [N, Gn, Gn, N, I, Gn] ).

many(5, "pięć", "pięciu", "pięcioma"). many(6, "sześć", "sześciu", "sześcioma").
many(7, "siedem", "siedmiu", "siedmioma"). many(8, "osiem", "ośmiu", "ośmioma").
many(9, "dziewięć", "dziewięciu", "dziewięcioma"). many(10, "dziesięć", "dziesięciu", "dziesięcioma").
many(11, "jedenaście", "jedenastu", "jedenastoma"). many(12, "dwanaście", "dwunastu", "dwunastoma").
many(13, "trzynaście", "trzynastu", "trzynastoma"). many(14, "czternaście", "czternastu", "czternastoma").
many(15, "piętnaście", "piętnastu", "piętnastoma"). many(16, "szesnaście", "szesnastu", "szesnastoma").
many(17, "siedemnaście", "siedemnastu", "siedemnastoma"). many(18, "osiemnaście", "osiemnastu", "osiemnastoma").
many(19, "dziewiętnaście", "dziewiętnastu", "dziewiętnastoma").
many(20, "dwadzieścia", "dwudziestu", "dwudziestoma"). many(30, "trzydzieści", "trzydziestu", "trzydziestoma").
many(40, "czterdzieści", "czterdziestu", "czterdziestoma").
many(50, "pięćdziesiąt", "pięćdziesięciu", "pięćdziesięcioma").
many(60, "sześćdziesiąt", "sześćdziesięciu", "sześćdziesięcioma").
many(70, "siedemdziesiąt", "siedemdziesięciu", "siedemdziesięcioma").
many(80, "osiemdziesiąt", "osiemdziesięciu", "osiemdziesięcioma").
many(90, "dziewięćdziesiąt", "dziewięćdziesięciu", "dziewięćdziesięcioma").
many(100, "sto", "stu", "stoma"). many(200, "dwieście", "dwustu", "dwustoma").
many(300, "trzysta", "trzystu", "trzystoma"). many(400, "czterysta", "czterystu", "czterystoma").
many(500, "pięćset", "pięciuset", "pięciuset"). many(600, "sześćset", "sześciuset", "sześciuset").
many(700, "siedemset", "siedmiuset", "siedmiuset"). many(800, "osiemset", "ośmiuset", "ośmiuset").
many(900, "dziewięćset", "dziewięciuset", "dziewięciuset").

%  Scale nouns (masculine): [Sg forms], [Pl forms]
scale(1000, ["tysiąc", "tysiąca", "tysiącowi", "tysiąc", "tysiącem", "tysiącu"],
            ["tysiące", "tysięcy", "tysiącom", "tysiące", "tysiącami", "tysiącach"]).
scale(1000000, Sg, Pl) :- scale_m("milion", "milionie", Sg, Pl).
scale(1000000000, Sg, Pl) :- scale_m("miliard", "miliardzie", Sg, Pl).
scale(1000000000000, Sg, Pl) :- scale_m("bilion", "bilionie", Sg, Pl).
scale_m(S, L, [S, G, D, S, I, L], [NP, GP, DP, NP, IP, PP]) :-
    append(S, "a", G), append(S, "owi", D), append(S, "em", I),
    append(S, "y", NP), append(S, "ów", GP), append(S, "om", DP), append(S, "ami", IP), append(S, "ach", PP).

%  pl_counted(+N, +Case, +p(Sg, Pl), -Form): the noun after a number.
%  nom/acc: 1 -> Sg; 2-4 (not 12-14) -> Pl in the case; else gen pl.
%  Other cases: 1 -> Sg; else Pl in the case. Masculine personal: gen pl.
pl_counted(N, C, P, W) :- pl_counted(N, C, m, P, W).
pl_counted(N, C, G, p(Sg, Pl), W) :-
    L2 is N mod 100, L1 is N mod 10,
    (   N =:= 1 -> pnf(Sg, C, W)
    ;   memberchk(C, [nom, acc])
    ->  (   G == mp -> pnf(Pl, gen, W)
        ;   L1 >= 2, L1 =< 4, \+ ( L2 >= 12, L2 =< 14 ) -> pnf(Pl, C, W)
        ;   pnf(Pl, gen, W)
        )
    ;   pnf(Pl, C, W)
    ).

% ---------------------------------------------------------------------------
% Cardinals: pl_card_words(+N, +Gender, +Case, -Words)
% "jeden" inside a larger number does not change: "dwadzieścia jeden", "dwudziestu jeden".
% ---------------------------------------------------------------------------

pl_card_words(0, _, C, [W]) :- !, num_forms(0, _, F), pnf(F, C, W).
pl_card_words(1, G, C, [W]) :- !, num_forms(1, G, F), pnf(F, C, W).
pl_card_words(N, G, C, Ws) :- card_scales([1000000000000, 1000000000, 1000000, 1000], N, G, C, Ws).

card_scales([], N, G, C, Ws) :- triple(N, G, C, Ws).
card_scales([S|Ss], N, G, C, Ws) :-
    K is N // S, R is N mod S,
    (   K =:= 0 -> W1 = []
    ;   scale(S, Sg, Pl),
        (   K =:= 1 -> pnf(Sg, C, SW), W1 = [SW]
        ;   triple(K, m, C, KW), pl_counted(K, C, p(Sg, Pl), SW), append(KW, [SW], W1)
        )
    ),
    card_scales(Ss, R, G, C, W2), append(W1, W2, Ws).

triple(N, G, C, Ws) :-
    H is (N // 100) * 100, T is N mod 100,
    ( H =:= 0 -> HW = [] ; num_forms(H, G, HF), pnf(HF, C, H1), HW = [H1] ),
    (   T =:= 0 -> TW = []
    ;   T =:= 1 -> TW = ["jeden"]
    ;   T < 20 -> num_forms(T, G, F), pnf(F, C, T1), TW = [T1]
    ;   T10 is (T // 10) * 10, U is T mod 10, num_forms(T10, G, TF), pnf(TF, C, T1),
        ( U =:= 0 -> TW = [T1] ; U =:= 1 -> TW = [T1, "jeden"] ; num_forms(U, G, UF), pnf(UF, C, U1), TW = [T1, U1] )
    ),
    append(HW, TW, Ws).

%  Collective numerals with "dzieci", "osoby"...: "dwoje dzieci", "pięciorga dzieci"
coll(2, "dwoje", "dwojg"). coll(3, "troje", "trojg"). coll(4, "czworo", "czworg").
coll(5, "pięcioro", "pięciorg"). coll(6, "sześcioro", "sześciorg"). coll(7, "siedmioro", "siedmiorg").
coll(8, "ośmioro", "ośmiorg"). coll(9, "dziewięcioro", "dziewięciorg"). coll(10, "dziesięcioro", "dziesięciorg").
coll_forms(V, [N, G, D, N, I, D]) :- coll(V, N, S), append(S, "a", G), append(S, "u", D), append(S, "iem", I).
pl_collective_words(N, C, [W]) :- coll_forms(N, F), pnf(F, C, W).

% ---------------------------------------------------------------------------
% Ordinals: pl_ord_words(+N, +GN, +Case, -Words), GN = m|f|n|pl
% Tens and units are both ordinal ("dwudziesty pierwszy"); hundreds and
% thousands before them stay cardinal ("dwa tysiące dwudziesty czwarty").
% ---------------------------------------------------------------------------

ord_stem(1, "pierwsz", hard). ord_stem(2, "drug", velar). ord_stem(3, "trzec", soft).
ord_stem(4, "czwart", hard). ord_stem(5, "piąt", hard). ord_stem(6, "szóst", hard).
ord_stem(7, "siódm", hard). ord_stem(8, "ósm", hard). ord_stem(9, "dziewiąt", hard).
ord_stem(10, "dziesiąt", hard). ord_stem(11, "jedenast", hard). ord_stem(12, "dwunast", hard).
ord_stem(13, "trzynast", hard). ord_stem(14, "czternast", hard). ord_stem(15, "piętnast", hard).
ord_stem(16, "szesnast", hard). ord_stem(17, "siedemnast", hard). ord_stem(18, "osiemnast", hard).
ord_stem(19, "dziewiętnast", hard). ord_stem(20, "dwudziest", hard). ord_stem(30, "trzydziest", hard).
ord_stem(40, "czterdziest", hard). ord_stem(50, "pięćdziesiąt", hard). ord_stem(60, "sześćdziesiąt", hard).
ord_stem(70, "siedemdziesiąt", hard). ord_stem(80, "osiemdziesiąt", hard). ord_stem(90, "dziewięćdziesiąt", hard).
ord_stem(100, "setn", hard). ord_stem(200, "dwusetn", hard). ord_stem(300, "trzechsetn", hard).
ord_stem(400, "czterechsetn", hard). ord_stem(500, "pięćsetn", hard). ord_stem(600, "sześćsetn", hard).
ord_stem(700, "siedemsetn", hard). ord_stem(800, "osiemsetn", hard). ord_stem(900, "dziewięćsetn", hard).
ord_stem(0, "zerow", hard).

pl_ord_end(hard, m, ["y", "ego", "emu", "y", "ym", "ym"]).
pl_ord_end(hard, f, ["a", "ej", "ej", "ą", "ą", "ej"]).
pl_ord_end(hard, n, ["e", "ego", "emu", "e", "ym", "ym"]).
pl_ord_end(hard, pl, ["e", "ych", "ym", "e", "ymi", "ych"]).
pl_ord_end(velar, m, ["i", "iego", "iemu", "i", "im", "im"]).
pl_ord_end(velar, f, ["a", "iej", "iej", "ą", "ą", "iej"]).
pl_ord_end(velar, n, ["ie", "iego", "iemu", "ie", "im", "im"]).
pl_ord_end(velar, pl, ["ie", "ich", "im", "ie", "imi", "ich"]).
pl_ord_end(soft, f, ["ia", "iej", "iej", "ią", "ią", "iej"]) :- !.
pl_ord_end(soft, G, E) :- pl_ord_end(velar, G, E).

ord_word(Stem, Type, GN, C, W) :- pl_ord_end(Type, GN, E), pnf(E, C, End), append(Stem, End, W).
pl_ordinal_word(V, GN, C, W) :- ord_stem(V, S, T), ord_word(S, T, GN, C, W).

pl_ord_words(0, GN, C, [W]) :- !, pl_ordinal_word(0, GN, C, W).
pl_ord_words(N, GN, C, Ws) :-
    R is N mod 1000, Hi is N - R,
    (   R =:= 0, scale_round(N, S, K)
    ->  scale_ord_stem(S, SS), ( K =:= 1 -> Pre = [] ; pl_compound_prefix(K, Pre) ),
        append(Pre, SS, Stem), ord_word(Stem, hard, GN, C, W),
        Hi2 is N - (N mod (S * 1000)), ( Hi2 =:= 0 -> Ws = [W] ; pl_card_words(Hi2, m, nom, HW), append(HW, [W], Ws) )
    ;   H is (R // 100) * 100, T is R mod 100,
        (   T =:= 0 -> Pref = Hi, pl_ordinal_word(H, GN, C, W1), OW = [W1]
        ;   Pref is Hi + H,
            (   T < 20 -> pl_ordinal_word(T, GN, C, W1), OW = [W1]
            ;   T10 is (T // 10) * 10, U is T mod 10, pl_ordinal_word(T10, GN, C, W1),
                ( U =:= 0 -> OW = [W1] ; pl_ordinal_word(U, GN, C, W2), OW = [W1, W2] )
            )
        ),
        ( Pref =:= 0 -> PW = [] ; pl_card_words(Pref, m, nom, PW) ),
        append(PW, OW, Ws)
    ).

scale_round(N, S, K) :-
    member(S, [1000000000, 1000000, 1000]), N mod S =:= 0,
    K0 is N // S, K is K0 mod 1000, K > 0, !.
scale_ord_stem(1000, "tysięczn"). scale_ord_stem(1000000, "milionow"). scale_ord_stem(1000000000, "miliardow").

%  First parts of compounds: 2 -> "dwu", 5 -> "pięcio", 25 -> "dwudziestopięcio",
%  100 -> "stu", 500 -> "pięćset" ("dwuletni", "pięcioletni", "stuletni").
pl_compound_prefix(N, P) :-
    H is (N // 100) * 100, T is N mod 100,
    ( H =:= 0 -> HP = [] ; H =< 400 -> many(H, _, HP, _) ; many(H, HP, _, _) ),
    (   T =:= 0 -> TP = []
    ;   T < 20 -> unit_prefix(T, TP)
    ;   T10 is (T // 10) * 10, U is T mod 10, unit_prefix(T10, TP1),
        ( U =:= 0 -> TP = TP1 ; unit_prefix(U, UP), append(TP1, UP, TP) )
    ),
    append(HP, TP, P), P \== [].
unit_prefix(1, "jedno"). unit_prefix(2, "dwu"). unit_prefix(3, "trzy"). unit_prefix(4, "cztero").
unit_prefix(V, P) :- V >= 5, many(V, _, G, _), append(S, "u", G), append(S, "o", P).

%  The (GN, Case) forms of N whose last word ends in S ("1-go", "2-gi", "21-szy"), in order.
pl_ord_forms_suffix(N, S, Forms) :-
    findall(GN-C, ( member(GN, [m, f, n, pl]), member(C, [nom, gen, dat, acc, ins, loc]),
                    pl_ord_words(N, GN, C, Ws), last(Ws, W), append(_, S, W) ), Forms0),
    dedup(Forms0, Forms).
dedup([], []).
dedup([X|Xs], [X|Ys]) :- exclude_eq(Xs, X, Zs), dedup(Zs, Ys).
exclude_eq([], _, []).
exclude_eq([Y|Ys], X, Zs) :- ( Y == X -> Zs = Zs1 ; Zs = [Y|Zs1] ), exclude_eq(Ys, X, Zs1).

% ---------------------------------------------------------------------------
% Decimals and fractions
% ---------------------------------------------------------------------------

%  "2,5" -> "dwa przecinek pięć", "3,05" -> "trzy przecinek zero pięć";
%  more than two decimals: digit by digit. The whole part takes the case.
pl_decimal_words(IntDs, FracDs, C, Ws) :-
    number_chars(I, IntDs), pl_card_words(I, m, C, IW),
    length(FracDs, L),
    (   L =< 2 -> pl_digits_reading(FracDs, FW)
    ;   pl_digit_words(FracDs, FW)
    ),
    append(IW, ["przecinek"|FW], Ws).

%  "3/4" -> "trzy czwarte", "1/2" -> "jedna druga", "5/8" -> "pięć ósmych"
pl_frac_words(A, B, C, Ws) :-
    pl_card_words(A, f, C, AW), pl_ord_words(B, f, C, BSg), pl_ord_words(B, pl, C, BPl), pl_ord_words(B, pl, gen, BG),
    L1 is A mod 10, L2 is A mod 100,
    (   A =:= 1 -> BW = BSg
    ;   memberchk(C, [nom, acc]) -> ( L1 >= 2, L1 =< 4, \+ ( L2 >= 12, L2 =< 14 ) -> BW = BPl ; BW = BG )
    ;   BW = BPl
    ),
    append(AW, BW, Ws).

%  Digits one by one; "05" -> "zero pięć".
pl_digit_words([], []).
pl_digit_words([D|Ds], [W|Ws]) :- number_chars(N, [D]), num_forms(N, m, F), pnf(F, nom, W), pl_digit_words(Ds, Ws).
pl_digits_reading(Ds, Ws) :-
    (   Ds = ['0'|Rest], Rest \== [] -> pl_digits_reading(Rest, W1), Ws = ["zero"|W1]
    ;   number_chars(N, Ds), pl_card_words(N, m, nom, Ws)
    ).

pl_group_digits(Ds, Out) :- reverse(Ds, R), group3(R, G), reverse(G, Out).
group3([A, B, C, D|Rest], [A, B, C, ' '|Out]) :- !, group3([D|Rest], Out).
group3(Ds, Ds).

% ---------------------------------------------------------------------------
% Parsing words: pl_num_word(Word, Value, Kind), Kind = unit|teen|ten|hundred|scale|zero
% ---------------------------------------------------------------------------

:- dynamic(pnw_built/0).
:- dynamic(pnw/4).                 % pnw(FirstChar, Word, Value, Kind)

pl_num_word(W, V, K) :-
    pnw_ensure, W = [F|_], pnw(F, W, V, K).
pnw_ensure :- pnw_built, !.
pnw_ensure :-
    forall(( member(G, [m, ma, mp, f, n]), num_forms(V, G, Fs), member(W0, Fs), pnw_kind(V, K) ), pnw_add(W0, V, K)),
    forall(( coll(V, _, _), coll_forms(V, Fs), member(W0, Fs) ), pnw_add(W0, V, unit)),
    forall(( scale(V, Sg, Pl), ( member(W0, Sg) ; member(W0, Pl) ) ), pnw_add(W0, V, scale)),
    assertz(pnw_built).
pnw_add(W0, V, K) :- pl_fold(W0, W), W = [F|_], ( pnw(F, W, V, K) -> true ; assertz(pnw(F, W, V, K)) ).
pnw_kind(0, zero) :- !.
pnw_kind(V, unit) :- V < 10, !.
pnw_kind(V, teen) :- V < 20, !.
pnw_kind(V, ten) :- V < 100, !.
pnw_kind(_, hundred).

%  pl_cardinal(-N)//: lowercase words in any case and gender.
pl_cardinal(0) --> [W], { pl_num_word(W, 0, zero) }.
pl_cardinal(N) --> pc_scaled(N, 1000000000000000), { N > 0 }.
pc_scaled(N, Max) --> pc_part(V, S, Max), pc_rest(R, S), { N is V + R }.
pc_rest(R, S) --> pc_scaled(R, S), !.
pc_rest(0, _) --> [].
pc_part(V, S, Max) --> pc_triple(K), [W], { pl_num_word(W, S, scale), S < Max, V is K * S }.
pc_part(V, S, Max) --> [W], { pl_num_word(W, S, scale), S < Max, V = S }.
pc_part(V, 1, Max) --> { 1 < Max }, pc_triple(V).
pc_triple(N) --> pc_h(H), pc_t(T), { N is H + T, N > 0 }.
pc_h(H) --> [W], { pl_num_word(W, H, hundred) }, !.
pc_h(0) --> [].
pc_t(T) --> [W], { pl_num_word(W, T, teen) }, !.
pc_t(T) --> [W], { pl_num_word(W, T10, ten) }, !, ( [U], { pl_num_word(U, U1, unit) } -> { T is T10 + U1 } ; { T = T10 } ).
pc_t(U) --> [W], { pl_num_word(W, U, unit) }, !.
pc_t(0) --> [].

%  pl_ordinal(-N, -GN, -Case)//: "dwa tysiące dwudziestym czwartym" -> 2024, m|n, loc|ins
pl_ordinal(N, GN, C) --> po_prefix(P), po_tail(V, GN, C), { N is P + V }.
po_prefix(P) --> pl_cardinal(P), { P mod 100 =:= 0 }.
po_prefix(0) --> [].
po_tail(V, GN, C) --> [W1], { ord_parse(W1, T, GN, C), T >= 20, T < 100, T mod 10 =:= 0 },
    [W2], { ord_parse(W2, U, GN, C), U >= 1, U =< 9, V is T + U }.
po_tail(V, GN, C) --> [W], { ord_parse(W, V, GN, C) }.

:- dynamic(pow_built/0).
:- dynamic(pow/5).                 % pow(FirstChar, Word, Value, GN, Case)
ord_parse(W, V, GN, C) :- pow_ensure, W = [F|_], pow(F, W, V, GN, C).
ord_parse(W, V, GN, C) :-                                  % "dwutysięcznym", "tysięczny"
    member(S-SS, [1000-"tysięczn", 1000000-"milionow", 1000000000-"miliardow"]),
    append(Pre, Rest, W), append(SS, End, Rest),
    once(( Pre == [] -> K = 1 ; between(2, 999, K), pl_compound_prefix(K, Pre) )),
    pl_ord_end(hard, GN, Es), nth1(I, Es, End), pl_case_index(C, I),
    V is K * S.
pow_ensure :- pow_built, !.
pow_ensure :-
    forall(( ord_stem(V, _, _), member(GN, [m, f, n, pl]), member(C, [nom, gen, dat, acc, ins, loc]),
             pl_ordinal_word(V, GN, C, W), W = [F|_] ),
           ( pow(F, W, V, GN, C) -> true ; assertz(pow(F, W, V, GN, C)) )),
    assertz(pow_built).

% ---------------------------------------------------------------------------
% Roman numerals
% ---------------------------------------------------------------------------

pl_roman(Cs, N) :-
    Cs = [_|_], prvals(Cs, Vs), prsum(Vs, N), N > 0, N < 4000, prwrite(N, W), W == Cs.
prvals([], []).
prvals([C|Cs], [V|Vs]) :- prval(C, V), prvals(Cs, Vs).
prval('I', 1). prval('V', 5). prval('X', 10). prval('L', 50). prval('C', 100). prval('D', 500). prval('M', 1000).
prsum([], 0).
prsum([V], V) :- !.
prsum([V, W|Vs], N) :- prsum([W|Vs], N0), ( V < W -> N is N0 - V ; N is N0 + V ).
prwrite(0, []) :- !.
prwrite(N, Cs) :-
    member(V-S, [1000-"M", 900-"CM", 500-"D", 400-"CD", 100-"C", 90-"XC", 50-"L", 40-"XL",
                 10-"X", 9-"IX", 5-"V", 4-"IV", 1-"I"]),
    N >= V, !, N1 is N - V, prwrite(N1, Rest), append(S, Rest, Cs).
