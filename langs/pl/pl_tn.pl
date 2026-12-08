%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(pl_tn, [ pl_normalize/3, pl_opt/3 ]).
:- use_module(lib/pl_chars).
:- use_module(lib/pl_numbers).
:- use_module(lib/pl_lexicon).
:- use_module(pl_tokens).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  Polish text normalization: written text -> spoken words.

    pl_normalize(+Options, +Chars, -Chars)
    Options (Key=Value, defaults first):
      range_style     = from_to | compact   "5-7 kg" -> "od pięciu do siedmiu kilogramów" / "pięć-siedem kilogramów"
      date_case       = gen | nom           "15 marca" -> "piętnastego marca" / "piętnasty marca"
      spell_acronyms  = true | false        "PKP" -> "pe ka pe"
      expand_abbreviations = true | false   "np." -> "na przykład"
      foreign_words   = true | false        "Google" -> "gugl"
      vocabulary      = [Word-Reading, ...] the caller's readings, checked first

    Numbers take their case from the preposition before them ("do 5 km" ->
    "do pięciu kilometrów", "z 5 osobami" -> "z pięcioma osobami", "o 14:30" ->
    "o czternastej trzydzieści"), their gender from the noun after them
    ("2 osoby" -> "dwie osoby", "5 studentów" -> "pięciu studentów", "3 dzieci"
    -> "troje dzieci"); ordinals agree with their noun ("w 2024 roku" -> "w dwa
    tysiące dwudziestym czwartym roku", "na 3. piętrze" -> "na trzecim piętrze").
*/

pl_opt(O, K, V) :- memberchk(K=V0, O), !, V = V0.
pl_opt(_, K, V) :- tn_default(K, V).
tn_default(range_style, from_to).
tn_default(date_case, gen).
tn_default(spell_acronyms, true).
tn_default(expand_abbreviations, true).
tn_default(foreign_words, true).
tn_default(vocabulary, []).

pl_normalize(O, In0, Out) :-
    pl_clean_input(In0, In),
    pl_tokens(In, Toks),
    tn_go(O, ctx(start, true, []), Toks, Chunks),
    tn_join(Chunks, Out).

%  ctx(PrevToken, SpaceBefore, PrevWordLower)
tn_go(_, _, [], []).
tn_go(O, Ctx, Toks, Chunks) :-
    Toks = [_|_],
    (   tn_rule(O, Ctx, Toks, Cs0, Rest) -> true
    ;   Toks = [T|Rest], T = t(Ty, Chars),
        ( Ty == s -> Cs0 = [c(Chars, space)] ; Cs0 = [c(Chars, raw)] )
    ),
    ( select(pw(PW), Cs0, Cs) -> true ; Cs = Cs0, PW = none ),
    append(Cs, Chunks1, Chunks),
    append(Used, Rest, Toks), !,
    tn_ctx(Ctx, Used, Ctx0),
    ( PW == none -> Ctx1 = Ctx0 ; Ctx0 = ctx(P, S, _), Ctx1 = ctx(P, S, PW) ),
    tn_go(O, Ctx1, Rest, Chunks1).

tn_ctx(Ctx, Used, Ctx1) :-
    (   append(_, [t(s, _)], Used) -> Ctx = ctx(P, _, W), Ctx1 = ctx(P, true, W)
    ;   last(Used, T),
        ( T = t(w, C) -> pl_fold(C, W) ; Ctx = ctx(_, _, W0), ( T = t(p, _) -> W = W0 ; W = [] ) ),
        Ctx1 = ctx(T, false, W)
    ).

tn_join(Chunks, Out) :- tn_join_(Chunks, none, Parts), append(Parts, Out).
tn_join_([], _, []).
tn_join_([c(Cs, K)|Rest], Prev, Parts) :-
    (   Prev = c(PCs, PK), PK \== space, K \== space, Cs \== [], PCs \== [],
        ( PK == conv ; K == conv ),
        last(PCs, A), tn_alnum(A), Cs = [B|_], tn_alnum(B)
    ->  Parts = [" ", Cs|Parts1]
    ;   Parts = [Cs|Parts1]
    ),
    tn_join_(Rest, c(Cs, K), Parts1).
tn_alnum(C) :- ( pl_letter(C) -> true ; pl_digit(C) ).

conv(Words, [c(Cs, conv)]) :- pl_join(" ", Words, Cs).

% ---- token helpers --------------------------------------------------------------------

p(C, [t(p, [C])|R], R).
sp([t(s, _)|R], R).
num(D, [t(n, D)|R], R).
word(W, [t(w, W)|R], R).
osp(T, R) :- ( sp(T, R) -> true ; R = T ).
next_tok(T, Toks) :- ( Toks = [t(s, _), T|_] -> true ; Toks = [T|_] ).
next_word(Toks, W) :- next_tok(t(w, W0), Toks), pl_fold(W0, W).

num_start(ctx(P, Sp, _)) :-
    ( Sp == true -> true ; P == start -> true ; P = t(w, _) -> true ; P = t(p, [C]), \+ memberchk(C, ".,") ).

% ---- written numbers: int(Digits) | dec(IntDigits, FracDigits) --------------------------

%  "1 250 000" (spaces between groups of three), "3,5"
w_number(V, T0, R) :-
    num(D1, T0, T1),
    (   length(D1, L1), L1 =< 3, w_groups(T1, G, T2), G \== [] -> append([D1|G], ID), T4 = T2
    ;   ID = D1, T4 = T1
    ),
    (   p((','), T4, T5), num(F, T5, R) -> V = dec(ID, F)
    ;   V = int(ID), R = T4
    ).
w_groups(T0, [G|Gs], R) :-
    T0 = [t(s, [S])|T1], memberchk(S, " \x00A0\\x202F\\x2009\"),
    num(G, T1, T2), length(G, 3), !,
    ( w_groups(T2, Gs, R) -> true ; Gs = [], R = T2 ).

%  Spoken words of a number in case C and gender G (coll: "dwoje").
number_words(int(D), G, C, Ws) :- !,
    length(D, L),
    (   D = ['0', _|_] -> pl_digits_reading(D, Ws)
    ;   L >= 16 -> pl_digit_words(D, Ws)
    ;   number_chars(N, D),
        ( G == coll, N >= 2, N =< 10 -> pl_collective_words(N, C, Ws) ; G == coll -> pl_card_words(N, m, C, Ws) ; pl_card_words(N, G, C, Ws) )
    ).
number_words(dec(I, F), _, C, Ws) :- pl_decimal_words(I, F, C, Ws).

% ---- the case of a number ----------------------------------------------------------------

num_case(ctx(_, _, PW), After, C) :-
    (   PW == [] -> C = nom
    ;   memberchk(PW, ["w", "we"]) -> C = loc
    ;   memberchk(PW, ["o", "po"]) -> ( time_after(After) -> C = loc ; C = acc )
    ;   memberchk(PW, ["z", "ze"]) -> ( lookahead_word(After, 10, ["do", "na"]) -> C = gen ; ins_noun_after(After) -> C = ins ; C = gen )
    ;   pl_prep_case(PW, C0) -> C = C0
    ;   C = nom
    ).

lookahead_word(T, N, Ws) :- N > 0, T = [Tok|Ts],
    ( Tok = t(w, W0), pl_fold(W0, W), memberchk(W, Ws) -> true ; N1 is N - 1, lookahead_word(Ts, N1, Ws) ).

%  "o 5:30", "po 18:00", "o godz. 5"
time_after(T) :-
    w_number(_, T, T1),
    (   T1 = [t(p, [':'])|_] -> true
    ;   next_word(T1, W), member(P, ["godz", "rano", "wieczor", "w nocy"]), append(P, _, W)
    ), !.
time_after(T) :- next_word(T, W), append("godz", _, W), !.

ins_noun_after(T) :- w_number(_, T, T1), next_word(T1, W), ( append(_, "ami", W) ; append(_, "mi", W) ), !.

%  The gender of a number from the noun after it.
noun_gender(T, N, G) :-
    (   next_word(T, W), W = [_, _|_]
    ->  L1 is N mod 10, L2 is N mod 100,
        (   pl_collective_noun(W), N >= 2, N =< 10 -> G = coll
        ;   pl_mp_noun(W), N >= 2 -> G = mp
        ;   not_noun(W) -> G = m
        ;   N =:= 1 -> ( one_masc_gen(W) -> G = ma ; append(_, "ę", W) -> G = f ; append(_, "ą", W) -> G = f ; sg_gender(W, G) )
        ;   L1 >= 2, L1 =< 4, \+ ( L2 >= 12, L2 =< 14 ), pl_fem_plural(W) -> G = f
        ;   G = m
        )
    ;   G = m
    ).
not_noun(W) :- memberchk(W, ["dla", "na", "do", "w", "z", "i", "a", "o", "po", "od", "za", "we", "ze", "że", "jak",
    "ale", "oraz", "lub", "czy", "to", "jest", "są", "nie", "się", "przy", "przez", "albo", "bo", "gdy", "tylko",
    "już", "też", "także", "razem", "było", "była", "był", "była", "ma", "mają", "dla"]).
few_gen(N) :- L1 is N mod 10, L2 is N mod 100, L1 >= 2, L1 =< 4, \+ ( L2 >= 12, L2 =< 14 ).
%  "1 dolara" (masculine genitive/accusative), not "jedna".
one_masc_gen(W) :- memberchk(W, ["psa", "dnia", "kota", "syna", "brata", "dolara", "funta", "franka", "chłopaka", "meczu",
    "gola", "pokoju", "domu", "roku", "miesiąca", "tygodnia", "razu", "punktu", "człowieka", "pracownika", "studenta",
    "ucznia", "klienta", "zawodnika", "kilometra", "metra", "litra", "kilograma", "złotego", "grosza", "centa"]).
%  "1 osobę" -> accusative, "z 1 osobą" -> instrumental: the noun's form decides.
one_case(1, T, G, C0, C) :- next_word(T, W), !,
    (   G == f, append(_, "ę", W) -> C = acc
    ;   G == f, append(_, "ą", W) -> ( C0 == acc -> C = acc ; memberchk(C0, [nom, gen]) -> C = ins ; C = C0 )
    ;   G == ma, C0 == nom -> C = acc
    ;   C = C0
    ).
one_case(_, _, _, C, C).
%  Gender of a noun in the nominative singular from its ending.
sg_gender(W, G) :-
    (   last(W, a) -> ( memberchk(W, ["mężczyzna", "kolega", "poeta", "artysta", "sportowca"]) -> G = m ; G = f )
    ;   ( last(W, o) ; last(W, e) ; last(W, 'ę') ; append(_, "um", W) ) -> G = n
    ;   ( append(_, "ść", W) ; memberchk(W, ["noc", "rzecz", "twarz", "mysz", "podróż", "sól", "krew", "brew", "wieś", "jesień", "pieśń", "przyjaźń", "dłoń", "sieć", "myśl", "postać", "chęć"]) ) -> G = f
    ;   G = m
    ).

% ---- rules ---------------------------------------------------------------------------------

tn_rule(O, Ctx, T, Cs, R) :- rule(O, Ctx, T, Cs, R), !.

rule(O, Ctx, T, Cs, R) :- r_vocabulary(O, Ctx, T, Cs, R).
rule(_, Ctx, T, Cs, R) :- r_url(Ctx, T, Cs, R).
rule(_, Ctx, T, Cs, R) :- r_card(Ctx, T, Cs, R).
rule(_, Ctx, T, Cs, R) :- r_phone(Ctx, T, Cs, R).
rule(O, Ctx, T, Cs, R) :- r_date(O, Ctx, T, Cs, R).
rule(_, Ctx, T, Cs, R) :- r_time(Ctx, T, Cs, R).
rule(O, Ctx, T, Cs, R) :- r_currency_before(O, Ctx, T, Cs, R).
rule(_, Ctx, T, Cs, R) :- r_decade(Ctx, T, Cs, R).
rule(O, Ctx, T, Cs, R) :- r_number(O, Ctx, T, Cs, R).
rule(O, Ctx, T, Cs, R) :- r_roman(O, Ctx, T, Cs, R).
rule(_, Ctx, T, Cs, R) :- r_sign(Ctx, T, Cs, R).
rule(O, Ctx, T, Cs, R) :- r_dash(O, Ctx, T, Cs, R).
rule(O, Ctx, T, Cs, R) :- r_abbreviation(O, Ctx, T, Cs, R).
rule(O, Ctx, T, Cs, R) :- r_foreign(O, Ctx, T, Cs, R).
rule(O, Ctx, T, Cs, R) :- r_acronym(O, Ctx, T, Cs, R).
rule(_, Ctx, T, Cs, R) :- r_symbol(Ctx, T, Cs, R).

% ---- the caller's vocabulary and foreign words -------------------------------------------

r_vocabulary(O, Ctx, T, Cs, R) :-
    pl_opt(O, vocabulary, Voc), Voc \== [],
    \+ Ctx = ctx(t(w, _), false, _),
    word(W, T, R), \+ R = [t(n, _)|_], pl_fold(W, L),
    member(K0-Sp, Voc), pl_fold(K0, L), !, Cs = [c(Sp, conv)].

r_foreign(O, Ctx, T, [c(Sp, conv)], R) :-
    pl_opt(O, foreign_words, true),
    \+ Ctx = ctx(t(w, _), false, _),
    T = [t(w, W0)|_], foreign_take(T, W1, R), pl_lower(W1, L), pl_foreign(L, Sp),
    W0 = [_|_], \+ R = [t(n, _)|_], \+ R = [t(w, _)|_].
foreign_take([t(w, A), t(p, [S]), t(w, B)|R], W, R) :- memberchk(S, "-'’"), append([A, [S], B], W).
foreign_take([t(w, A)|R], A, R).

% ---- web and e-mail addresses ----------------------------------------------------------------

r_url(_, T0, Cs, R) :-
    T0 = [t(w, _)|_],
    (   T0 = [t(w, Pr), t(p, [':']), t(p, ['/']), t(p, ['/'])|T], memberchk(Pr, ["http", "https"]) -> true
    ;   T = T0
    ),
    T = [t(w, _)|_],
    url_parts(T, Parts, R), Parts = [_, _|_], url_ok(Parts),
    url_words(Parts, Ws), conv(Ws, Cs).
url_parts(T, [w(W)|Ps], R) :-
    ( T = [t(w, W)|T1] ; T = [t(n, W)|T1] ), !,
    (   T1 = [t(p, [S]), Nx|T2], url_sep(S, SW), ( Nx = t(w, _) ; Nx = t(n, _) )
    ->  Ps = [sep(SW)|Ps1], url_parts([Nx|T2], Ps1, R)
    ;   Ps = [], R = T1
    ).
url_sep('.', "kropka").
url_sep('@', "małpa").
url_sep('_', "podkreślnik").
url_sep('-', "myślnik").
url_sep('/', "ukośnik").
url_ok(Parts) :-
    (   memberchk(sep("małpa"), Parts) -> true
    ;   ( append(Host, [sep("ukośnik")|_], Parts) -> true ; Host = Parts ),
        last(Host, w(Tld0)), pl_lower(Tld0, Tld),
        memberchk(Tld, ["pl", "com", "net", "org", "eu", "io", "info", "de", "uk", "ai", "app", "dev", "me", "tv", "gov", "edu", "ua", "cz"]),
        Host = [w(First), _|_], \+ pl_all_digits(First)
    ).
url_words([], []).
url_words([w(W)|Ps], Ws) :- !,
    (   pl_all_digits(W) -> number_words(int(W), m, nom, NW), append(NW, Ws1, Ws)
    ;   pl_lower(W, L), ( L == "www" -> Ws = ["wu", "wu", "wu"|Ws1] ; Ws = [L|Ws1] )
    ),
    url_words(Ps, Ws1).
url_words([sep(S)|Ps], [S|Ws]) :- url_words(Ps, Ws).

% ---- card numbers and phones --------------------------------------------------------------------

r_card(Ctx, T, Cs, R) :-
    num_start(Ctx),
    num(G1, T, T1), length(G1, 4), digit_groups(T1, Gs, R), length(Gs, 3), maplist(len4, Gs),
    maplist(pl_digit_words, [G1|Gs], Wss), append(Wss, Ws), conv(Ws, Cs).
len4(G) :- length(G, 4).
digit_groups(T, [G|Gs], R) :-
    sp(T, T1), num(G, T1, T2), length(G, L), L >= 2, L =< 4,
    ( digit_groups(T2, Gs, R) -> true ; Gs = [], R = T2 ).

%  "+48 123 456 789", "+48 22 123 45 67", "(22) 123 45 67", "123-456-789"
r_phone(Ctx, T, Cs, R) :-
    num_start(Ctx),
    (   p('+', T, T1), num(CC, T1, T2) -> pl_digits_reading(CC, CW), Pre = ["plus"|CW], osp(T2, T3), phone_groups(T3, Gs, R)
    ;   p('(', T, T1), num(A, T1, T2), p(')', T2, T3), length(A, 2), osp(T3, T4), phone_groups(T4, Gs0, R), Gs = [A|Gs0], Pre = []
    ;   num(A, T, T1), length(A, 3), p('-', T1, T2), num(B, T2, T3), length(B, 3), p('-', T3, T4), num(C, T4, R), length(C, 3),
        Gs = [A, B, C], Pre = []
    ),
    append(Gs, Ds), length(Ds, 9), length(Gs, NG), NG >= 3,
    \+ R = [t(p, [',']), t(n, _)|_],
    maplist(pl_digits_reading, Gs, Wss), append(Wss, Ws0), append(Pre, Ws0, Ws), conv(Ws, Cs).
phone_groups(T, [G|Gs], R) :-
    num(G, T, T1), length(G, L), L >= 2, L =< 3,
    ( phone_sep(T1, T2), T2 = [t(n, _)|_], phone_groups(T2, Gs, R) -> true ; Gs = [], R = T1 ).
phone_sep(T, R) :- ( sp(T, R) -> true ; p('-', T, R) ).

% ---- dates ------------------------------------------------------------------------------------

%  "15.03.2024", "15.03.2024 r.", "2024-03-15": the day an ordinal (genitive by
%  default: "piętnastego marca"), the year an ordinal genitive + "roku".
r_date(O, Ctx, T, Cs, R) :-
    num_start(Ctx),
    (   num(DD, T, T1), p(S, T1, T2), memberchk(S, "./"), num(MM, T2, T3), p(S, T3, T4), num(YY, T4, R0),
        length(DD, LD), LD =< 2, length(MM, LM), LM =< 2, length(YY, 4)
    ;   num(YY, T, T1), length(YY, 4), p('-', T1, T2), num(MM, T2, T3), length(MM, 2), p('-', T3, T4),
        num(DD, T4, R0), length(DD, 2)
    ),
    number_chars(D, DD), number_chars(M, MM), D >= 1, D =< 31, M >= 1, M =< 12,
    \+ ( R0 = [t(p, [_]), t(n, _)|_] ),
    date_case(O, Ctx, T, C),
    pl_ord_words(D, m, C, DW), pl_month(M, _, MG), number_chars(Y, YY), pl_ord_words(Y, m, gen, YW),
    (   osp(R0, R1), word(RW, R1, R2), ( RW == "r", p('.', R2, R) ; RW == "roku", R = R2 ) -> true
    ;   R = R0
    ),
    append([DW, [MG], YW, ["roku"]], Ws), conv(Ws, Cs).

date_case(O, ctx(_, _, PW), T, C) :-
    (   PW \== [], ( pl_prep_case(PW, _) ; memberchk(PW, ["w", "we"]) )
    ->  num_case(ctx(_, _, PW), T, C0), ( memberchk(C0, [acc, nom, dat]) -> C = gen ; C = C0 )
    ;   pl_opt(O, date_case, C)
    ).

% ---- times -------------------------------------------------------------------------------------

%  "14:30" -> "czternasta trzydzieści", "o 8:00" -> "o ósmej", "przed 9:15" -> "przed dziewiątą piętnaście"
r_time(Ctx, T, Cs, R) :-
    num_start(Ctx),
    num(HH, T, T1), p(':', T1, T2), num(MM, T2, R0),
    length(HH, LH), LH =< 2, length(MM, 2),
    number_chars(H, HH), number_chars(M, MM), H =< 24, M =< 59,
    (   p(':', R0, R1), num(SS, R1, R), length(SS, 2) -> true ; SS = [], R = R0 ),
    time_case(Ctx, C),
    ( H =:= 0 -> HW = ["zero"] ; pl_ord_words(H, f, C, HW) ),
    ( M =:= 0 -> MW = [] ; pl_digits_reading(MM, MW) ),
    ( SS == [] -> SW = [] ; pl_digits_reading(SS, SW) ),
    append([HW, MW, SW], Ws), conv(Ws, Cs).
time_case(ctx(_, _, PW), C) :-
    (   memberchk(PW-C0, ["godzina"-nom, "godziny"-gen, "godzinie"-loc, "godzinę"-acc, "godziną"-ins]) -> C = C0
    ;   memberchk(PW, ["o", "po", "w"]) -> C = loc
    ;   memberchk(PW, ["na", "za"]) -> C = acc
    ;   memberchk(PW, ["z", "ze"]) -> C = gen
    ;   PW \== [], pl_prep_case(PW, C0) -> C = C0
    ;   C = nom
    ).

% ---- money with a symbol before -------------------------------------------------------------------

%  "$100" -> "sto dolarów", "€5 mln" -> "pięć milionów euro"
r_currency_before(O, Ctx, T, Cs, R) :-
    num_start(Ctx),
    p(Sym, T, T1), pl_currency([Sym], U, Sub),
    w_number(V, T1, T2),
    num_case(Ctx, T2, C),
    (   osp(T2, T3), scale_after(T3, S, R) -> scale_words(V, S, C, SW), counted_after_scale(U, UW), append(SW, UW, Ws)
    ;   R = T2, money_words(O, V, C, U, Sub, Ws)
    ),
    conv(Ws, Cs).

%  "5 mln", "5 tys." (a scale word written out is kept by the number rule)
scale_after(T, S, R) :-
    word(W, T, T1),
    (   T1 = [t(p, ['.'])|R0], append(W, ".", WD), pl_scale_abbr(WD, S), \+ abbr_sentence_end(R0) -> R = R0
    ;   pl_scale_abbr(W, S), R = T1
    ).

%  N + scale noun in case C: "pięć milionów", "dwa przecinek pięć miliona"
scale_words(V, S, C, Ws) :-
    scale_paradigm(S, P),
    (   V = int(D) -> number_chars(N, D), pl_card_words(N, m, C, NW), pl_counted(N, C, P, SW)
    ;   number_words(V, m, C, NW), P = p(Sg, _), nth1(2, Sg, SW)
    ),
    append(NW, [SW], Ws).
scale_paradigm(1000, p(["tysiąc", "tysiąca", "tysiącowi", "tysiąc", "tysiącem", "tysiącu"],
                       ["tysiące", "tysięcy", "tysiącom", "tysiące", "tysiącami", "tysiącach"])).
scale_paradigm(S, p([St, G, D, St, I, L], [NP, GP, DP, NP, IP, PP])) :-
    member(S-St-L, [1000000-"milion"-"milionie", 1000000000-"miliard"-"miliardzie", 1000000000000-"bilion"-"bilionie"]),
    append(St, "a", G), append(St, "owi", D), append(St, "em", I),
    append(St, "y", NP), append(St, "ów", GP), append(St, "om", DP), append(St, "ami", IP), append(St, "ach", PP).

%  After a scale noun the unit is genitive plural: "pięć milionów złotych".
counted_after_scale(u(NC, _, A, After), Ws) :-
    pl_paradigm(NC, p(_, Pl)), nth1(2, Pl, NW),
    ( A == none -> AW = [] ; pl_adj_form(A, pl, gen, AF), AW = [AF] ),
    append([[NW], AW, After], Ws).

money_words(_, V, C, U, Sub, Ws) :-
    (   V = dec(I, F), Sub \== none, length(F, LF), LF =< 2
    ->  ( LF =:= 1 -> append(F, "0", F2) ; F2 = F ),
        number_chars(IN, I), number_chars(FN, F2),
        unit_words(int(I), IN, C, U, IW),
        (   FN =:= 0 -> Ws = IW
        ;   unit_words(int(F2), FN, C, Sub, FW), append(IW, FW, Ws)
        )
    ;   value_n(V, N), unit_words(V, N, C, U, Ws)
    ).
value_n(int(D), N) :- !, number_chars(N, D).
value_n(dec(_, _), dec).

%  Number + unit in case C: "dwadzieścia jeden kilometrów", "dwa metry kwadratowe",
%  "dwa przecinek pięć kilograma", "pięć procent".
unit_words(V, N, C, u(NC, G, A, After), Ws) :-
    pl_paradigm(NC, P),
    number_words(V, G, C, NW),
    (   N == dec -> P = p(Sg, _), ( NC == procent -> UW = "procent" ; nth1(2, Sg, UW) ), Slot = sg-gen
    ;   pl_counted(N, C, G, P, UW), counted_slot(N, C, G, Slot)
    ),
    adj_words(A, G, Slot, AW),
    append([NW, [UW], AW, After], Ws).

%  Which form of the noun was taken: sg-Case | pl-Case.
counted_slot(N, C, G, S) :-
    L1 is N mod 10, L2 is N mod 100,
    (   N =:= 1 -> S = sg-C
    ;   memberchk(C, [nom, acc]) -> ( G \== mp, L1 >= 2, L1 =< 4, \+ ( L2 >= 12, L2 =< 14 ) -> S = pl-C ; S = pl-gen )
    ;   S = pl-C
    ).
adj_words(none, _, _, []) :- !.
adj_words(A, G, sg-C, [W]) :- !, adj_gender(G, AG), pl_adj_form(A, AG, C, W0),
    ( G == ma, C == acc -> pl_adj_form(A, m, gen, W) ; W = W0 ).
adj_words(A, _, pl-C, [W]) :- pl_adj_form(A, pl, C, W).
adj_gender(ma, m) :- !.
adj_gender(mp, m) :- !.
adj_gender(G, G).

% ---- decades: "lata 90.", "w latach 90-tych", "lat 80." ------------------------------------------------

r_decade(ctx(_, true, PW), T, Cs, R) :-
    memberchk(PW-C, ["lata"-nom, "lat"-gen, "latach"-loc, "latami"-ins, "latom"-dat]),
    num(D, T, T1), number_chars(N, D), N mod 10 =:= 0, length(D, L), memberchk(L, [2, 4]),
    (   p('.', T1, R), \+ abbr_sentence_end(R) -> true
    ;   p('-', T1, T2), word(S, T2, R), memberchk(S, ["te", "tych", "ych", "tymi", "ymi", "e"]) -> true
    ;   R = T1
    ),
    pl_ord_words(N, pl, C, Ws), conv(Ws, Cs).

% ---- numbers with what follows them ---------------------------------------------------------------

r_number(O, Ctx, T, Cs, R) :-
    num_start(Ctx),
    w_number(V, T, T1),
    \+ ( p('.', T1, T2), num(_, T2, _) ),
    num_case(Ctx, T, C),
    (   V = int(D), number_chars(N, D), number_after(O, Ctx, N, D, C, T1, Cs, R) -> true
    ;   V = dec(_, _), osp(T1, T2), scale_after(T2, S, T3)                % "12,6 mln"
    ->  scale_words(V, S, C, SW),
        (   osp(T3, T4), unit_chars(T4, U, T5), \+ T5 = [t(w, _)|_], ( pl_currency(U, Un, _) ; pl_unit(U, Un) )
        ->  counted_after_scale(Un, UW), append(SW, UW, Ws), R = T5
        ;   Ws = SW, R = T3, U = []
        ),
        conv(Ws, Cs0), end_dot(U, R, Cs0, Cs)
    ;   unit_after(O, V, C, T1, Cs, R) -> true
    ;   range_start(O, Ctx, V, T1, Cs, R) -> true
    ;   V = int(D), number_chars(N, D), noun_gender(T1, N, G), one_case(N, T1, G, C, C2),
        ( C2 == nom, G \== mp, G \== coll, few_gen(N), next_word(T1, NW), append(_, "ów", NW) -> C1 = gen ; C1 = C2 ),
        number_words(V, G, C1, Ws), conv(Ws, Cs), R = T1
    ;   number_words(V, m, C, Ws), conv(Ws, Cs), R = T1
    ).
%  "1.2.3", "192.168.1.1": "jeden kropka dwa kropka trzy"
r_number(_, Ctx, T, Cs, R) :-
    num_start(Ctx),
    num(D, T, T1), dotted(T1, Ds, R), Ds \== [],
    maplist(int_nom, [D|Ds], Wss), dotted_join(Wss, Ws), conv(Ws, Cs).
int_nom(D, W) :- number_words(int(D), m, nom, W).
dotted(T, [D|Ds], R) :- p('.', T, T1), num(D, T1, T2), !, ( dotted(T2, Ds, R) -> true ; Ds = [], R = T2 ).
dotted_join([W], W).
dotted_join([W|Ws], Out) :- Ws \== [], dotted_join(Ws, Rest), append(W, ["kropka"|Rest], Out).

number_after(_, _, A, _, C, T1, Cs, R) :-                     % "3/4" -> "trzy czwarte"
    p('/', T1, T2), num(BD, T2, R), \+ ( p('/', R, R1), num(_, R1, _) ),
    number_chars(B, BD), A >= 1, B >= 2, B =< 100, A < B, BD \= ['0'|_],
    pl_frac_words(A, B, C, Ws), conv(Ws, Cs).
number_after(_, _, N, _, _, T1, Cs, R) :-                     % "5-letni", "100-lecie", "2-pokojowe"
    p(('-'), T1, T2), word(W, T2, R), pl_fold(W, F), pl_compound_root(F), !,
    pl_compound_prefix(N, P), append(P, F, Out), Cs = [c(Out, conv)].
number_after(_, Ctx, N, _, C0, T1, Cs, R) :-                 % "1-go", "2-gi", "21-szy", "3. miejsce"
    (   p(('-'), T1, T2), word(S0, T2, R), pl_fold(S0, S), length(S, LS), LS =< 4
    ->  pl_ord_forms_suffix(N, S, Forms), Forms \== []
    ;   p(('.'), T1, R), R = [t(s, _), t(w, [L|_])|_], pl_lower_letter(L), N >= 1, N < 1000,
        findall(GN-Cx, ( member(GN, [m, f, n, pl]), member(Cx, [nom, gen, dat, acc, ins, loc]) ), Forms)
    ),
    ord_target(R, RT), choose_form(C0, RT, Forms, GN1-C1), pl_ord_words(N, GN1, C1, Ws), conv(Ws, Cs0),
    Cs = Cs0, Ctx = Ctx.
number_after(_, Ctx, N, _, C0, T1, Cs, R) :-                 % "w 2024 roku", "na 3 piętrze"
    N >= 1, osp(T1, T2), word(W0, T2, _), pl_fold(W0, W),
    ordinal_noun_case(Ctx, W, C0, GN, C), ordinal_not_cardinal(N, W, GN, C0), !,
    pl_ord_words(N, GN, C, Ws), conv(Ws, Cs), R = T1.
number_after(_, Ctx, N, D, C0, T1, Cs, R) :-                 % "2024 r." -> "...czwarty rok"
    length(D, 4), osp(T1, T2), word("r", T2, T3), p(('.'), T3, R0),
    (   abbr_sentence_end(R0) -> R = [t(p, [('.')])|R0] ; R = R0 ),
    (   Ctx = ctx(_, _, PW), month_word(PW) -> C = gen ; C = C0 ),
    year_noun(C, GW), pl_ord_words(N, m, C, Ws0), append(Ws0, [GW], Ws), conv(Ws, Cs).
number_after(_, Ctx, N, D, _, T1, Cs, R) :-                  % "15 marca 2024", "w marcu 2024"
    length(D, 4), N >= 1000, Ctx = ctx(_, _, PW), month_word(PW), !,
    pl_ord_words(N, m, gen, Ws0),
    (   osp(T1, T2), word("roku", T2, R) -> append(Ws0, ["roku"], Ws) ; Ws = Ws0, R = T1 ),
    conv(Ws, Cs).
number_after(O, Ctx, N, _, C0, T1, Cs, R) :-                 % "15 marca" -> "piętnastego marca"
    N >= 1, N =< 31, month_follows(T1), !,
    (   Ctx = ctx(_, _, PW), PW \== [], ( pl_prep_case(PW, _) ; memberchk(PW, ["w", "we"]) )
    ->  ( memberchk(C0, [acc, nom, dat]) -> C = gen ; C = C0 )
    ;   pl_opt(O, date_case, C)
    ),
    pl_ord_words(N, m, C, Ws), conv(Ws, Cs), R = T1.
number_after(_, _, N, D, C, T1, Cs, R) :-                    % "5 mln zł"
    osp(T1, T2), scale_after(T2, S, T3), !,
    scale_words(int(D), S, C, SW),
    (   osp(T3, T4), unit_chars(T4, U, T5), \+ T5 = [t(w, _)|_], ( pl_currency(U, Un, _) ; pl_unit(U, Un) )
    ->  counted_after_scale(Un, UW), append(SW, UW, Ws), R = T5
    ;   Ws = SW, R = T3, U = []
    ),
    conv(Ws, Cs0), end_dot(U, R, Cs0, Cs), N = N.

month_word(W) :- pl_month(_, N, G), ( W == G ; W == N ), !.
month_word(W) :- memberchk(W, ["styczniu", "lutym", "marcu", "kwietniu", "maju", "czerwcu", "lipcu", "sierpniu",
    "wrześniu", "październiku", "listopadzie", "grudniu"]).

%  A month name next, or after "do/-" and another day: "od 1 do 15 maja".
month_follows(T1) :-
    osp(T1, T2),
    (   word(W0, T2, _), pl_fold(W0, W), pl_month(_, _, W) -> true
    ;   ( word(P0, T2, T3), pl_fold(P0, P), memberchk(P, ["do", "i"]), osp(T3, T4) ; p(D, T2, T4), memberchk(D, "-–—") ),
        num(D2, T4, T5), length(D2, L), L =< 2, month_follows(T5)
    ).

year_noun(nom, "rok"). year_noun(gen, "roku"). year_noun(dat, "rokowi"). year_noun(acc, "rok").
year_noun(ins, "rokiem"). year_noun(loc, "roku").

%  "w 23. i 87. minucie": the noun after the last ordinal of the list.
ord_target(R, RT) :-
    (   R = [t(s, _), t(w, C0), t(s, _), t(n, _), t(p, [('.')])|R1], pl_fold(C0, Cj), memberchk(Cj, ["i", "lub", "oraz", "albo", "a"])
    ->  ord_target(R1, RT)
    ;   R = [t(p, [(',')]), t(s, _), t(n, _), t(p, [('.')])|R1] -> ord_target(R1, RT)
    ;   RT = R
    ).

%  Among the forms that fit: the preposition's case, the gender and number of the noun after it.
choose_form(C0, R, Forms, F) :-
    noun_after_gns(R, Gs),
    (   C0 \== nom, member(G-C0, Gs), member(G-C0, Forms) -> F = G-C0
    ;   member(F, Gs), member(F, Forms) -> true
    ;   C0 \== nom, member(G-C0, Forms) -> F = G-C0
    ;   Forms = [F|_]
    ), !.

%  What the noun's ending allows (gender or plural, case), likeliest first.
noun_after_gns(R, Gs) :-
    (   next_word(R, W), W = [_, _|_] -> noun_gns(W, Gs) ; Gs = [m-nom] ).
noun_gns(W, Gs) :- findall(GN-C, pl_noun_form(W, GN, C), Gs0), Gs0 \== [], !, dedup_gns(Gs0, Gs).
noun_gns(W, Gs) :-
    (   append(_, "ach", W) -> Gs = [pl-loc]
    ;   append(_, "ami", W) -> Gs = [pl-ins]
    ;   append(_, "ów", W) -> Gs = [pl-gen]
    ;   append(_, "owi", W) -> Gs = [m-dat]
    ;   append(_, "om", W) -> Gs = [pl-dat]
    ;   append(_, "em", W) -> Gs = [m-ins, n-ins]
    ;   append(_, "ą", W) -> Gs = [f-ins, f-acc]
    ;   append(_, "ę", W) -> Gs = [f-acc]
    ;   append(_, "ie", W) -> Gs = [m-loc, f-loc, f-dat, n-loc, n-nom, pl-nom]
    ;   append(_, "ze", W) -> Gs = [m-loc, n-loc, f-loc, f-dat]
    ;   last(W, E),
        (   E == u -> Gs = [m-loc, m-gen, n-loc, n-dat]
        ;   E == a -> Gs = [f-nom, m-gen, n-gen, pl-nom]
        ;   E == o -> Gs = [n-nom, n-acc]
        ;   E == e -> Gs = [n-nom, n-acc, pl-nom, pl-acc, f-dat, m-loc]
        ;   memberchk(E, "yi") -> Gs = [f-gen, pl-nom, pl-acc, f-dat, f-loc]
        ;   Gs = [m-nom, m-acc]
        )
    ).

dedup_gns([], []).
dedup_gns([X|Xs], [X|Ys]) :- dedup_rm(Xs, X, Zs), dedup_gns(Zs, Ys).
dedup_rm([], _, []).
dedup_rm([Y|Ys], X, Zs) :- ( Y == X -> Zs = Zs1 ; Zs = [Y|Zs1] ), dedup_rm(Ys, X, Zs1).

%  "21 lat" is a count, "2021 rok" a year; "na 3 piętrze" cannot be a count
%  ("na 3 piętrach"); "wiek" in the singular is always an ordinal.
ordinal_not_cardinal(N, W, GN, C0) :-
    (   append("wiek", _, W) -> GN \== pl
    ;   append("rok", _, W), N >= 1000 -> true
    ;   append("lat", _, W), N >= 1000 -> fail
    ;   pl_ordinal_noun(Stem, G, NC), append(Stem, _, W), pl_paradigm(NC, P),
        \+ ( member(Cx, [C0, nom]), pl_counted(N, Cx, G, P, F), F == W )
    ), !.

%  Nouns an ordinal without a suffix agrees with: their forms and the preposition decide the case.
ordinal_noun_case(ctx(_, _, PW), W, C0, GN, C) :-
    pl_ordinal_noun(Stem, G, NC), append(Stem, _, W),
    pl_paradigm(NC, p(Sg, Pl)),
    findall(GN0-Cx, ( ( nth1(I, Sg, W), GN0 = G ; nth1(I, Pl, W), GN0 = pl ), pl_case_index(Cx, I) ), Ms),
    Ms \== [], !,
    (   member(GN-C0, Ms) -> C = C0
    ;   memberchk(PW, ["w", "we", "o", "po", "na", "przy"]), member(GN-loc, Ms) -> C = loc
    ;   Ms = [GN-C|_]
    ).

%  Number + unit or currency: "5 km", "o 5%", "12,50 zł", "100 km/h"
unit_after(O, V, C, T1, Cs, R) :-
    osp(T1, T2), unit_chars(T2, U, T3), U \== [],
    \+ T3 = [t(w, _)|_], \+ T3 = [t(n, _)|_],
    (   pl_currency(U, Un, Sub) -> money_words(O, V, C, Un, Sub, Ws)
    ;   pl_unit(U, Un) -> value_n(V, N), unit_words(V, N, C, Un, Ws)
    ),
    R = T3, conv(Ws, Cs0), end_dot(U, R, Cs0, Cs).

%  "... 100 szt." at the end of a sentence: the abbreviation's dot ends it too.
end_dot(U, R, Cs0, Cs) :-
    ( last(U, ('.')), abbr_sentence_end(R) -> append(Cs0, [c(".", raw)], Cs) ; Cs = Cs0 ).

%  Unit characters: letters, ²³°%‰/, a dot of an abbreviation ("szt.", "godz.").
unit_chars(T, U, R) :-
    unit_pieces(T, Ps, R0), Ps \== [], append(Ps, U0),
    (   unit_known(U0) -> U = U0, R = R0
    ;   append(U1, ".", U0), unit_known(U1) -> U = U1, R = [t(p, [('.')])|R0]
    ;   U = U0, R = R0
    ).
unit_known(U) :- ( pl_unit(U, _) ; pl_currency(U, _, _) ), !.
unit_pieces(T, [P|Ps], R) :-
    unit_piece(T, P, T1), !,
    ( unit_pieces(T1, Ps, R) -> true ; Ps = [], R = T1 ).
unit_piece([t(w, W)|R], W, R).
unit_piece([t(p, [C])|R], [C], R) :- memberchk(C, "²³°%‰/℃$€£¥₴₽₿µ").
unit_piece([t(p, [('.')])|R], ".", R) :-
    (   R = [t(s, _), t(w, [U|_])|_] -> \+ pl_upper_letter(U) ; true ).
unit_piece([t(n, D)|R], D, R) :- memberchk(D, ["2", "3"]).

%  A dash after a number: from_to "od pięciu do siedmiu" / compact "pięć-siedem"
range_start(O, Ctx, V, T1, Cs, R) :-
    pl_opt(O, range_style, from_to), V = int(D),
    p(Dash, T1, T2), memberchk(Dash, "-–—"), T2 = [t(n, _)|_],
    \+ ( Ctx = ctx(_, _, PW), ( pl_prep_case(PW, _) ; memberchk(PW, ["w", "we", "o", "po", "z", "ze", "na", "za"]) ) ),
    number_chars(N, D), pl_card_words(N, m, gen, Ws),
    Cs = [c("od", conv), c(" ", space)|Cs1], conv(Ws, Cs1), R = T1.

% ---- Roman numerals --------------------------------------------------------------------------------

%  "XXI wiek" / "w XXI wieku", "XX w.", "Jan Paweł II" -> "Jan Paweł Drugi",
%  "Elżbieta II" -> "Elżbieta Druga", "rozdział IV" -> "rozdział czwarty"
r_roman(_, Ctx, T, Cs, R) :-
    word(W, T, R0), W = [_|_], pl_roman(W, N), \+ R0 = [t(p, [('-')])|_],
    (   osp(R0, R1), word("w", R1, R2), p(('.'), R2, R3)
    ->  num_case(Ctx, R3, C0), ( C0 == acc -> C = nom ; C = C0 ), pl_ord_words(N, m, C, OW),
        wiek_form(C, WF), append(OW, [WF], Ws),
        ( abbr_sentence_end(R3) -> R = [t(p, [('.')])|R3] ; R = R3 )
    ;   osp(R0, R1), word(NW0, R1, _), pl_fold(NW0, NW), ordinal_noun_case(Ctx, NW, nom, GN, C)
    ->  pl_ord_words(N, GN, C, Ws), R = R0
    ;   Ctx = ctx(t(w, [P|PR]), true, PW), pl_upper_letter(P), \+ roman_noun(PW)
    ->  ( last(PR, a) -> G = f ; G = m ), pl_ord_words(N, G, nom, Ws0), cap_all(Ws0, Ws), R = R0
    ;   W = [_, _|_], Ctx = ctx(t(w, [L|_]), true, PW), ( pl_lower_letter(L) ; roman_noun(PW) )
    ->  noun_gns(PW, Gs), ( roman_noun(PW, G0) -> true ; G0 = _ ),
        ( member(GN-C, Gs), GN \== pl, GN = G0 -> true ; member(GN-C, Gs), GN \== pl -> true ; GN = m, C = nom ),
        pl_ord_words(N, GN, C, Ws), R = R0
    ;   W = [_, _|_], osp(R0, R1), R1 = [t(w, [L|_])|_], pl_lower_letter(L)
    ->  noun_after_gns(R0, [GN-C|_]), pl_ord_words(N, GN, C, Ws), R = R0
    ),
    conv(Ws, Cs).
roman_noun(W) :- roman_noun(W, _).
roman_noun(W, G) :- member(S-G, ["rozdzia"-m, "częś"-f, "tom"-m, "klas"-f, "punkt"-m, "etap"-m, "akt"-m, "sezon"-m,
    "odcin"-m, "lig"-f, "edycj"-f, "kadencj"-f, "sobór"-m, "sobor"-m, "zjazd"-m, "zjeźdz"-m, "festiwal"-m, "kongres"-m,
    "liceum"-n, "księg"-f, "pułk"-m, "dywizj"-f, "korpus"-m, "sektor"-m, "stopi"-m, "grup"-f, "kategori"-f, "piętr"-n,
    "wydzia"-m, "oddzia"-m, "symfoni"-f]), append(S, _, W), !.
wiek_form(nom, "wiek"). wiek_form(gen, "wieku"). wiek_form(dat, "wiekowi"). wiek_form(acc, "wiek").
wiek_form(ins, "wiekiem"). wiek_form(loc, "wieku").
cap_all([], []).
cap_all([W|Ws], [C|Cs]) :- pl_cap(W, C), cap_all(Ws, Cs).

% ---- signs, dashes, symbols ----------------------------------------------------------------------------

r_sign(Ctx, T, [c(SW, conv)], R) :-
    num_start(Ctx), \+ Ctx = ctx(t(w, _), false, _), \+ Ctx = ctx(t(n, _), _, _),
    p(S, T, R), memberchk(S-SW, [('-')-"minus", '−'-"minus", ('+')-"plus", '±'-"plus minus"]),
    R = [t(n, _)|_].

r_dash(O, ctx(t(n, _), Sp, _), T, Cs, R) :-
    ( Sp == false -> p(D, T, R) ; p(D, T, R0), memberchk(D, "–—"), sp(R0, R) ),
    memberchk(D, "-–—"), R = [t(n, _)|_],
    (   pl_opt(O, range_style, from_to) -> Cs = [c(" do ", conv), pw("do")]
    ;   Cs = [c("-", raw), pw([])]
    ).
r_dash(_, ctx(t(n, _), false, _), T, [c(" do ", conv), pw("do")], R) :- p((':'), T, R), R = [t(n, _)|_].   % "3:1"
r_dash(_, ctx(t(w, W), false, _), T, [c(" ", space)], R) :-                                               % "F-16", "COVID-19"
    p(('-'), T, R), R = [t(n, _)|_], ( pl_all_upper(W) -> true ; pl_word_acronym(W, _) -> true ; W = [_, _|_] ).
r_dash(_, ctx(t(w, _), false, _), T, [c(" ", space)], R) :- p(('/'), T, R), R = [t(w, _)|_].

r_symbol(ctx(P, Sp, _), T, Cs, R) :-
    p(S, T, R),
    (   pl_symbol_word([S], W) -> true
    ;   Sp == true, P = t(n, _), R = [t(s, _), t(n, _)|_],
        memberchk(S-W, [('-')-"minus", ('/')-"podzielić przez", ('*')-"razy", (':')-"podzielić przez", '–'-"minus"])
    ),
    ( S == ('@') -> R = [t(s, _)|_] ; true ),
    Cs = [c(W, conv)].
r_symbol(_, T, [c("numer", conv)], R) :- p('№', T, R).
r_symbol(_, T, [c("hasztag", conv)], R) :- p(('#'), T, R), R = [t(w, _)|_].
r_symbol(_, T, [], R) :- p(S, T, R), memberchk(S, "™®").
r_symbol(ctx(t(n, _), _, _), T, [c("na", conv)], R) :- word(X, T, R), memberchk(X, ["x", "×"]), R = [t(n, _)|_].

% ---- abbreviations -------------------------------------------------------------------------------------

r_abbreviation(O, Ctx, T, Cs, R) :-
    pl_opt(O, expand_abbreviations, true),
    T = [t(w, _)|_], \+ Ctx = ctx(t(w, _), false, _),
    abbr_take(T, 8, Raw0),
    ( Raw0 = [F|RR], pl_upper_letter(F), pl_lower_char(F, LF), Raw = [LF|RR], Cap = true ; Raw = Raw0, Cap = false ),
    pl_abbreviation(A0, Sp00, Cond), append(A0, After, Raw), \+ ( After = [C|_], pl_letter(C) ),
    abbr_inflect(A0, Ctx, Sp00, Sp0),
    ( Cap == true -> A0 = [_|AR], A = [F|AR], pl_cap(Sp0, Sp1) ; A = A0, Sp1 = Sp0 ),
    abbr_tokens(A, T, R),
    abbr_ok(Cond, Ctx, R),
    (   last(A, ('.')), abbr_sentence_end(R), memberchk(A0, ["itd.", "itp.", "n.e.", "p.n.e.", "br.", "b.r.", "ub.r."])
    ->  append(Sp1, ".", Sp)
    ;   Sp = Sp1
    ),
    ( abbr_forms(A0, _) -> pl_fold(Sp0, K) ; exclude_dot(A0, K0), pl_fold(K0, K) ),
    Cs = [c(Sp, conv), pw(K)].
%  "na ul. Długiej" -> "na ulicy Długiej", "o godz. 20:00" -> "o godzinie dwudziestej"
abbr_inflect(A, ctx(_, _, PW), Sp0, Sp) :-
    (   abbr_forms(A, Fs), abbr_case(PW, C) -> pl_case_index(C, I), nth1(I, Fs, Sp) ; Sp = Sp0 ).
abbr_case(PW, C) :-
    (   memberchk(PW, ["na", "w", "we", "przy", "o", "po"]) -> C = loc
    ;   memberchk(PW, ["z", "ze", "do", "od", "spod", "obok", "koło", "u", "dla", "około", "ok", "według", "wg"]) -> C = gen
    ;   memberchk(PW, ["przed", "za", "pod", "nad", "między"]) -> C = ins
    ;   memberchk(PW, ["przez"]) -> C = acc
    ;   memberchk(PW, ["dzięki", "ku"]) -> C = dat
    ).
abbr_forms("ul.", ["ulica", "ulicy", "ulicy", "ulicę", "ulicą", "ulicy"]).
abbr_forms("al.", ["aleja", "alei", "alei", "aleję", "aleją", "alei"]).
abbr_forms("pl.", ["plac", "placu", "placowi", "plac", "placem", "placu"]).
abbr_forms("os.", ["osiedle", "osiedla", "osiedlu", "osiedle", "osiedlem", "osiedlu"]).
abbr_forms("woj.", ["województwo", "województwa", "województwu", "województwo", "województwem", "województwie"]).
abbr_forms("godz.", ["godzina", "godziny", "godzinie", "godzinę", "godziną", "godzinie"]).
abbr_forms("art.", ["artykuł", "artykułu", "artykułowi", "artykuł", "artykułem", "artykule"]).
abbr_forms("ust.", ["ustęp", "ustępu", "ustępowi", "ustęp", "ustępem", "ustępie"]).
abbr_forms("rozdz.", ["rozdział", "rozdziału", "rozdziałowi", "rozdział", "rozdziałem", "rozdziale"]).
abbr_forms("pkt", ["punkt", "punktu", "punktowi", "punkt", "punktem", "punkcie"]).
abbr_forms("pkt.", ["punkt", "punktu", "punktowi", "punkt", "punktem", "punkcie"]).
abbr_forms("str.", ["strona", "strony", "stronie", "stronę", "stroną", "stronie"]).
abbr_forms("s.", ["strona", "strony", "stronie", "stronę", "stroną", "stronie"]).
abbr_forms("nr", ["numer", "numeru", "numerowi", "numer", "numerem", "numerze"]).
abbr_forms("nr.", ["numer", "numeru", "numerowi", "numer", "numerem", "numerze"]).
abbr_forms("pow.", ["powiat", "powiatu", "powiatowi", "powiat", "powiatem", "powiecie"]).
abbr_forms("gm.", ["gmina", "gminy", "gminie", "gminę", "gminą", "gminie"]).
exclude_dot([], []).
exclude_dot([C|Cs], Os) :- ( C == ('.') -> Os = Os1 ; Os = [C|Os1] ), exclude_dot(Cs, Os1).
abbr_sentence_end([]).
abbr_sentence_end([t(s, _)]).
abbr_sentence_end([t(s, _), t(w, [C|Cs])|_]) :- pl_upper_letter(C), \+ ( Cs = [_|_], pl_all_upper([C|Cs]) ).
abbr_take(_, 0, []) :- !.
abbr_take([], _, []).
abbr_take([t(Ty, Cs)|Ts], N, Out) :-
    (   Ty == s -> Out = []
    ;   N1 is N - 1, abbr_take(Ts, N1, Out1), append(Cs, Out1, Out)
    ).
abbr_tokens([], T, T) :- !.
abbr_tokens(A, [t(_, Cs)|Ts], R) :- append(Cs, A1, A), abbr_tokens(A1, Ts, R).
abbr_ok(any, _, _).
abbr_ok(before_number, _, R) :- next_tok(t(n, _), R).
abbr_ok(after_number, ctx(t(n, _), _, _), _).
abbr_ok(before_capital, _, R) :- next_tok(t(w, [U|_]), R), pl_upper_letter(U).

% ---- acronyms ----------------------------------------------------------------------------------------------

r_acronym(O, Ctx, T, Cs, R) :-
    word(W, T, R),
    \+ Ctx = ctx(t(w, _), false, _),
    (   pl_word_acronym(W, Sp) -> ( memberchk(' ', Sp) -> pl_opt(O, spell_acronyms, true) ; true ), Cs = [c(Sp, conv)]
    ;   pl_all_upper(W), pl_opt(O, spell_acronyms, true),
        ( W = [_, _|_] -> true ; R = [t(n, _)|_] ; R = [t(p, [('-')]), t(n, _)|_] ; Ctx = ctx(t(n, _), false, _) ),
        \+ pl_roman(W, _),
        maplist(letter_words, W, LWs), append(LWs, Ws), conv(Ws, Cs)
    ).
letter_words(C, Ws) :-
    ( pl_letter_name(C, N) -> true ; pl_lower_char(C, L), N = [L] ),
    pl_split_spaces(N, Ws).
