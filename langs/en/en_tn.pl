%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(en_tn, [ en_normalize/3, en_opt/3 ]).
:- use_module(lib/en_chars).
:- use_module(lib/en_numbers).
:- use_module(lib/en_lexicon).
:- use_module(en_tokens).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  English text normalization: written text -> spoken words.

    en_normalize(+Options, +Chars, -Chars)
    Options (Key=Value, defaults first):
      and_style       = us | uk            "105" -> "one hundred five" / "one hundred and five"
      date_order      = mdy | dmy          "03/04/2024" -> March fourth / the third of April
      spell_acronyms  = true | false       "FBI" -> "f b i"
      expand_abbreviations = true | false  "Dr. Smith" -> "doctor Smith"
      vocabulary      = [Word-Reading, ...] the caller's readings, checked first
*/

en_opt(O, K, V) :- memberchk(K=V0, O), !, V = V0.
en_opt(_, K, V) :- opt_default(K, V).
opt_default(and_style, us).
opt_default(date_order, mdy).
opt_default(spell_acronyms, true).
opt_default(expand_abbreviations, true).
opt_default(vocabulary, []).

en_normalize(O, In0, Out) :-
    en_clean_input(In0, In),
    en_tokens(In, Toks),
    tn_go(O, ctx(start, true, []), Toks, Chunks),
    tn_join(Chunks, Out).

tn_go(_, _, [], []).
tn_go(O, Ctx, Toks, Chunks) :-
    Toks = [_|_],
    (   rule(O, Ctx, Toks, Cs, Rest) -> true
    ;   Toks = [T|Rest], T = t(Ty, Chars), ( Ty == s -> Cs = [c(Chars, space)] ; Cs = [c(Chars, raw)] )
    ),
    append(Cs, Chunks1, Chunks),
    append(Used, Rest, Toks), !,
    tn_ctx(Ctx, Used, Ctx1),
    tn_go(O, Ctx1, Rest, Chunks1).
tn_ctx(Ctx, Used, Ctx1) :-
    (   append(_, [t(s, _)], Used) -> Ctx = ctx(P, _, W), Ctx1 = ctx(P, true, W)
    ;   last(Used, T),
        ( T = t(w, C) -> en_lower(C, W) ; Ctx = ctx(_, _, W0), ( T = t(p, _) -> W = W0 ; W = [] ) ),
        Ctx1 = ctx(T, false, W)
    ).

tn_join(Chunks, Out) :- tn_join_(Chunks, none, Parts), append(Parts, Out).
tn_join_([], _, []).
tn_join_([c(Cs, K)|Rest], Prev, Parts) :-
    (   Prev = c(PCs, PK), PK \== space, K \== space, Cs \== [], PCs \== [], ( PK == conv ; K == conv ),
        last(PCs, A), alnum(A), Cs = [B|_], alnum(B)
    ->  Parts = [" ", Cs|Parts1]
    ;   Parts = [Cs|Parts1]
    ),
    tn_join_(Rest, c(Cs, K), Parts1).
alnum(C) :- ( en_letter(C) -> true ; en_digit(C) ).

conv(Words, [c(Cs, conv)]) :- en_join(" ", Words, Cs).

p(C, [t(p, [C])|R], R).
sp([t(s, _)|R], R).
num(D, [t(n, D)|R], R).
word(W, [t(w, W)|R], R).
osp(T, R) :- ( sp(T, R) -> true ; R = T ).
next_tok(T, Toks) :- ( Toks = [t(s, _), T|_] -> true ; Toks = [T|_] ).
next_word(Toks, W) :- next_tok(t(w, W0), Toks), en_lower(W0, W).

num_start(ctx(P, Sp, _)) :-
    ( Sp == true -> true ; P == start -> true ; P = t(w, _) -> true ; P = t(p, [C]), \+ memberchk(C, ".,") ).
and(O, A) :- ( en_opt(O, and_style, uk) -> A = true ; A = false ).

% ---- written numbers: int(D) | dec(I, F) ----------------------------------------------------

%  "1,250,000", "3.14", ".5", "1,250.75"
w_number(V, T0, R) :-
    (   num(D1, T0, T1)
    ->  (   length(D1, L1), L1 =< 3, groups(T1, G, T2), G \== [] -> append([D1|G], ID), T4 = T2 ; ID = D1, T4 = T1 ),
        (   p(('.'), T4, T5), num(F, T5, R), \+ ( p(('.'), R, R6), num(_, R6, _) ) -> V = dec(ID, F)
        ;   V = int(ID), R = T4
        )
    ;   p(('.'), T0, T1), num(F, T1, R), V = dec([], F)
    ).
groups(T0, [G|Gs], R) :- p((','), T0, T1), num(G, T1, T2), length(G, 3), !, ( groups(T2, Gs, R) -> true ; Gs = [], R = T2 ).

number_words(O, int(D), Ws) :- !,
    length(D, L),
    (   D = ['0', _|_] -> en_digit_words(D, Ws)
    ;   L >= 16 -> en_digit_words(D, Ws)
    ;   number_chars(N, D), and(O, A), en_card_words(N, A, Ws)
    ).
number_words(_, dec(I, F), Ws) :- en_decimal_words(I, F, Ws).
is_one(int(D)) :- number_chars(1, D).

% ---- rules -----------------------------------------------------------------------------------

rule(O, Ctx, T, Cs, R) :- rule_(O, Ctx, T, Cs, R), !.
rule_(O, Ctx, T, Cs, R) :- r_vocabulary(O, Ctx, T, Cs, R).
rule_(_, Ctx, T, Cs, R) :- r_url(Ctx, T, Cs, R).
rule_(_, Ctx, T, Cs, R) :- r_phone(Ctx, T, Cs, R).
rule_(O, Ctx, T, Cs, R) :- r_date(O, Ctx, T, Cs, R).
rule_(O, Ctx, T, Cs, R) :- r_time(O, Ctx, T, Cs, R).
rule_(O, Ctx, T, Cs, R) :- r_money(O, Ctx, T, Cs, R).
rule_(O, Ctx, T, Cs, R) :- r_month_day(O, Ctx, T, Cs, R).
rule_(O, Ctx, T, Cs, R) :- r_number(O, Ctx, T, Cs, R).
rule_(O, Ctx, T, Cs, R) :- r_roman(O, Ctx, T, Cs, R).
rule_(_, Ctx, T, Cs, R) :- r_sign(Ctx, T, Cs, R).
rule_(_, Ctx, T, Cs, R) :- r_dash(Ctx, T, Cs, R).
rule_(O, Ctx, T, Cs, R) :- r_abbreviation(O, Ctx, T, Cs, R).
rule_(O, Ctx, T, Cs, R) :- r_acronym(O, Ctx, T, Cs, R).
rule_(O, Ctx, T, Cs, R) :- r_symbol(O, Ctx, T, Cs, R).

r_vocabulary(O, Ctx, T, [c(Sp, conv)], R) :-
    en_opt(O, vocabulary, Voc), Voc \== [], \+ Ctx = ctx(t(w, _), false, _),
    word(W, T, R), \+ R = [t(n, _)|_], en_lower(W, L), member(K0-Sp, Voc), en_lower(K0, L), !.

% ---- e-mail and web addresses ----------------------------------------------------------------

r_url(_, T0, Cs, R) :-
    T0 = [t(w, _)|_],
    (   T0 = [t(w, Pr), t(p, [(':')]), t(p, [('/')]), t(p, [('/')])|T], memberchk(Pr, ["http", "https"]) -> true ; T = T0 ),
    T = [t(w, _)|_],
    url_parts(T, Parts, R), Parts = [_, _|_], url_ok(Parts),
    url_words(Parts, Ws), conv(Ws, Cs).
url_parts(T, [w(W)|Ps], R) :-
    ( T = [t(w, W)|T1] ; T = [t(n, W)|T1] ), !,
    (   T1 = [t(p, [S]), Nx|T2], url_sep(S, SW), ( Nx = t(w, _) ; Nx = t(n, _) )
    ->  Ps = [sep(SW)|Ps1], url_parts([Nx|T2], Ps1, R)
    ;   Ps = [], R = T1
    ).
url_sep(('.'), "dot"). url_sep(('@'), "at"). url_sep('_', "underscore"). url_sep(('-'), "dash"). url_sep(('/'), "slash").
url_ok(Parts) :-
    (   memberchk(sep("at"), Parts) -> true
    ;   ( append(Host, [sep("slash")|_], Parts) -> true ; Host = Parts ),
        last(Host, w(Tld0)), en_lower(Tld0, Tld),
        memberchk(Tld, ["com", "org", "net", "edu", "gov", "io", "co", "uk", "us", "ca", "de", "ai", "app", "dev", "info", "biz", "me", "tv"]),
        Host = [w(First), _|_], \+ en_all_digits(First)
    ).
url_words([], []).
url_words([w(W)|Ps], Ws) :- !,
    (   en_all_digits(W) -> en_digit_words(W, NW), append(NW, Ws1, Ws)
    ;   en_lower(W, L), ( L == "www" -> Ws = ["w", "w", "w"|Ws1] ; Ws = [L|Ws1] )
    ),
    url_words(Ps, Ws1).
url_words([sep(S)|Ps], [S|Ws]) :- url_words(Ps, Ws).

% ---- phones: "(555) 123-4567", "555-123-4567", "+1 800 555 1234" ---------------------------------

r_phone(Ctx, T, Cs, R) :-
    num_start(Ctx),
    (   p(('+'), T, T1), num(CC, T1, T2), osp(T2, T3) -> en_digit_words(CC, CW), Pre = ["plus"|CW]
    ;   num(['1'], T, T1), p(('-'), T1, T3) -> Pre = ["one"]
    ;   T3 = T, Pre = []
    ),
    (   p('(', T3, T4), num(A, T4, T5), p(')', T5, T6), osp(T6, T7) -> true
    ;   num(A, T3, T5), ( p(('-'), T5, T7) ; p(('.'), T5, T7) ; sp(T5, T7) )
    ),
    length(A, 3), num(B, T7, T8), length(B, 3), ( p(('-'), T8, T9) ; p(('.'), T8, T9) ; sp(T8, T9) ),
    num(C, T9, R), length(C, 4),
    en_digit_words(A, AW), en_digit_words(B, BW), en_digit_words(C, CW2),
    phrase_join([Pre, AW, BW, CW2], Ws), conv(Ws, Cs).
%  Groups separated by commas for the pauses.
phrase_join(Gs0, Ws) :- exclude_empty(Gs0, Gs), comma_groups(Gs, Ws).
exclude_empty([], []).
exclude_empty([G|Gs], Out) :- ( G == [] -> Out = Out1 ; Out = [G|Out1] ), exclude_empty(Gs, Out1).
comma_groups([G], G).
comma_groups([G|Gs], Ws) :- Gs \== [], last(G, L), append(L, ",", L2), append(I, [L], G), append(I, [L2], G2),
    comma_groups(Gs, W1), append(G2, W1, Ws).

% ---- dates ------------------------------------------------------------------------------------------

%  "3/15/2024", "2024-03-15", "15.03.2024"
r_date(O, Ctx, T, Cs, R) :-
    num_start(Ctx),
    (   num(YY, T, T1), length(YY, 4), p(('-'), T1, T2), num(MM, T2, T3), p(('-'), T3, T4), num(DD, T4, R), Style = mdy
    ;   num(A, T, T1), p(S, T1, T2), memberchk(S, "/."), num(B, T2, T3), p(S, T3, T4), num(YY, T4, R),
        length(YY, LY), memberchk(LY, [2, 4]), length(A, LA), LA =< 2, length(B, LB), LB =< 2,
        (   S == ('.') -> DD = A, MM = B, Style = dmy
        ;   en_opt(O, date_order, dmy) -> DD = A, MM = B, Style = dmy
        ;   MM = A, DD = B, Style = mdy
        )
    ),
    \+ ( R = [t(p, [_]), t(n, _)|_] ),
    number_chars(D, DD), number_chars(M, MM), D >= 1, D =< 31, M >= 1, M =< 12, number_chars(Y, YY),
    en_month(M, MN, _), en_ord_words(D, false, DW), ( length(YY, 2) -> en_card_words(Y, false, YW0), year2(YY, YW0, YW) ; en_year_words(Y, YW) ),
    (   Style == mdy -> append(DW, [], DW2), append([[MN], DW2, YW], Ws0), add_comma_after(MN, DW2, Ws0, Ws)
    ;   append([["the"], DW, ["of", MN], YW], Ws)
    ),
    conv(Ws, Cs).
year2(['0', D], _, ["oh", W]) :- !, number_chars(N, [D]), en_card_words(N, false, [W]).
year2(_, W, W).
add_comma_after(_, DW, Ws0, Ws) :- length(DW, L), L1 is L + 1, length(P, L1), append(P, S, Ws0), append(PI, [PL], P), append(PL, ",", PL2), append(PI, [PL2], P2), append(P2, S, Ws).

%  "March 15", "March 15th, 2024", "15 March 2024", "15th of March"
r_month_day(_, _, T, Cs, R) :-
    word(MW0, T, T1a), ( month_word(MW0) -> MW = MW0, T1 = T1a ; month_abbr(MW0, MW), p(('.'), T1a, T1) ), sp(T1, T2), num(DD, T2, T3), length(DD, LD), LD =< 2,
    number_chars(D, DD), D >= 1, D =< 31,
    ( word(Suf, T3, T4), memberchk(Suf, ["st", "nd", "rd", "th"]) -> true ; T4 = T3 ),
    \+ T4 = [t(p, [(':')])|_],
    en_ord_words(D, false, DW),
    (   p((','), T4, T5), sp(T5, T6), num(YY, T6, R), length(YY, 4) -> number_chars(Y, YY), en_year_words(Y, YW), append(DW, [","], DW1), Comma = true
    ;   R = T4, YW = [], Comma = false, DW1 = DW
    ),
    (   Comma == true -> last_comma(DW, DWc), append([[MW], DWc, YW], Ws) ; append([[MW], DW1], Ws) ),
    conv(Ws, Cs).
r_month_day(_, Ctx, T, Cs, R) :-
    num_start(Ctx),
    num(DD, T, T1), length(DD, LD), LD =< 2, number_chars(D, DD), D >= 1, D =< 31,
    ( word(Suf, T1, T2), memberchk(Suf, ["st", "nd", "rd", "th"]) -> true ; T2 = T1 ),
    sp(T2, T3), ( word("of", T3, T4), sp(T4, T5) -> true ; T5 = T3 ), word(MW, T5, T6), month_word(MW),
    en_ord_words(D, false, DW),
    (   sp(T6, T7), num(YY, T7, R), length(YY, 4) -> number_chars(Y, YY), en_year_words(Y, YW) ; R = T6, YW = [] ),
    append([["the"], DW, ["of", MW], YW], Ws), conv(Ws, Cs).
last_comma(Ws0, Ws) :- append(I, [L], Ws0), append(L, ",", L2), append(I, [L2], Ws).
month_word(W) :- en_month(_, W, _), !.
month_abbr(A, M) :- en_month(_, M, K), en_lower(A, K), A \== "May", !.
month_abbr("Sept", "September").

% ---- times: "3:30 pm", "10:00", "3pm", "14:30" -------------------------------------------------------

r_time(_, Ctx, T, Cs, R) :-
    num_start(Ctx),
    num(HH, T, T1), length(HH, LH), LH =< 2, number_chars(H, HH), H =< 24,
    (   p((':'), T1, T2), num(MM, T2, T3), length(MM, 2), number_chars(M, MM), M =< 59 -> true
    ;   M = none, T3 = T1
    ),
    (   ampm(T3, AP, R) -> true
    ;   M \== none, AP = [], R = T3
    ),
    ( AP \== [] -> H >= 1, H =< 12 ; true ),
    en_card_words(H, false, HW),
    (   M == none -> MW = []
    ;   M =:= 0 -> ( AP == [] -> MW = ["o'clock"] ; MW = [] )
    ;   M < 10 -> en_card_words(M, false, [MW1]), MW = ["oh", MW1]
    ;   en_card_words(M, false, MW)
    ),
    append([HW, MW, AP], Ws), conv(Ws, Cs).
ampm(T, AP, R) :-
    osp(T, T1),
    (   word(W, T1, T2), en_lower(W, L), memberchk(L-AP, ["am"-["a", "m"], "pm"-["p", "m"]]), R = T2
    ;   word(A, T1, T2), en_lower(A, AL), memberchk(AL-AP, ["a"-["a", "m"], "p"-["p", "m"]]),
        p(('.'), T2, T3), word(M, T3, T4), en_lower(M, "m"), p(('.'), T4, R0),
        ( R0 = [t(s, _), t(w, [U|_])|_], en_upper_letter(U) -> R = [t(p, [('.')])|R0] ; R0 == [] -> R = [t(p, [('.')])] ; R = R0 )
    ), !.

% ---- money: "$1.50", "$5M", "$1.5 billion", "€20", "20¢", "100 USD" -----------------------------------

r_money(O, Ctx, T, Cs, R) :-
    num_start(Ctx),
    (   T = [t(w, [C1, C2|Cr]), t(p, [('$')])|T1a], memberchk([C1, C2|Cr], ["US", "C", "A"]) -> append([C1, C2|Cr], "$", Sym), T1 = T1a
    ;   T = [t(w, ['C']), t(p, [('$')])|T1] -> Sym = "C$"
    ;   T = [t(w, ['A']), t(p, [('$')])|T1] -> Sym = "A$"
    ;   p(S, T, T1), Sym = [S]
    ),
    en_currency(Sym, Sg, Pl, SubSg, SubPl),
    w_number(V, T1, T2),
    (   scale_after(T2, Sc, R) -> scale_name(Sc, SN), number_words(O, V, NW), append([NW, [SN], [Pl]], Ws)
    ;   R = T2, money_words(O, V, Sg, Pl, SubSg, SubPl, Ws)
    ),
    conv(Ws, Cs).
r_money(O, Ctx, T, Cs, R) :-                                  % "100 USD", "20¢", "5 euros" stays
    num_start(Ctx),
    w_number(V, T, T1), osp(T1, T2),
    (   word(Code, T2, R) ; p(S, T2, R), Code = [S] ),
    en_currency(Code, Sg, Pl, SubSg, SubPl), \+ memberchk(Code, ["$", "€", "£"]),
    money_words(O, V, Sg, Pl, SubSg, SubPl, Ws), conv(Ws, Cs).

scale_after(T, S, R) :-
    (   word(W, T, R), en_scale_abbr(W, S), \+ memberchk(W, ["m", "b"])
    ;   sp(T, T1), word(W, T1, R), memberchk(W, ["thousand", "million", "billion", "trillion"]), en_scale_abbr(W, S)
    ), !.
scale_name(1000, "thousand"). scale_name(1000000, "million"). scale_name(1000000000, "billion"). scale_name(1000000000000, "trillion").

money_words(O, V, Sg, Pl, SubSg, SubPl, Ws) :-
    (   V = dec(I, F), SubSg \== [], length(F, 2)
    ->  ( I == [] -> IN = 0 ; number_chars(IN, I) ), number_chars(FN, F),
        ( IN =:= 0 -> IW = [] ; en_card_words(IN, false, IW0), ( IN =:= 1 -> U = Sg ; U = Pl ), append(IW0, [U], IW) ),
        ( FN =:= 0 -> FW = [] ; en_card_words(FN, false, FW0), ( FN =:= 1 -> SU = SubSg ; SU = SubPl ), append(FW0, [SU], FW) ),
        ( IW == [], FW == [] -> Ws = ["zero", Pl] ; IW \== [], FW \== [] -> append([IW, ["and"], FW], Ws) ; append(IW, FW, Ws) )
    ;   number_words(O, V, NW), ( is_one(V) -> U = Sg ; U = Pl ), split_words(U, UW), append(NW, UW, Ws)
    ).
split_words(W, Ws) :- en_split_spaces(W, Ws).

% ---- numbers with what follows them -------------------------------------------------------------------

r_number(O, Ctx, T, Cs, R) :-
    num_start(Ctx),
    w_number(V, T, T1),
    \+ ( p(('.'), T1, T2), num(_, T2, _) ),
    (   V = int(D), T = [t(n, D)|_], number_chars(N, D), number_after(O, Ctx, N, D, T1, Cs, R) -> true   % not "1,992"
    ;   unit_after(O, V, T1, Cs, R) -> true
    ;   number_words(O, V, Ws), conv(Ws, Cs), R = T1
    ).
r_number(_, Ctx, T, Cs, R) :-                                 % "1.2.3", "192.168.1.1"
    num_start(Ctx), num(D, T, T1), dotted(T1, Ds, R), Ds \== [],
    maplist(int_nom, [D|Ds], Wss), dotted_join(Wss, Ws), conv(Ws, Cs).
int_nom(D, W) :- ( D = ['0', _|_] -> en_digit_words(D, W) ; number_chars(N, D), en_card_words(N, false, W) ).
dotted(T, [D|Ds], R) :- p(('.'), T, T1), num(D, T1, T2), !, ( dotted(T2, Ds, R) -> true ; Ds = [], R = T2 ).
dotted_join([W], W).
dotted_join([W|Ws], Out) :- Ws \== [], dotted_join(Ws, Rest), append(W, ["dot"|Rest], Out).
scale_after_word(T, S, R) :- word(W, T, R), en_scale_abbr(W, S), memberchk(W, ["K", "M", "B", "bn", "mn", "tn"]), !.

number_after(_, _, N, _, T1, Cs, R) :-                         % "21st", "2nd", "100th"
    word(S, T1, R), memberchk(S, ["st", "nd", "rd", "th", "ST", "ND", "RD", "TH"]),
    en_ord_words(N, false, Ws), conv(Ws, Cs).
number_after(_, _, N, D, T1, Cs, R) :-                         % "1990s", "'90s", "1900s"
    word(S, T1, R), memberchk(S, ["s"]), ( length(D, 4) ; length(D, 2) ),
    ( length(D, 4) -> en_year_words(N, Ws0) ; en_card_words(N, false, Ws0) ),
    append(I, [L], Ws0), en_plural(L, LP), append(I, [LP], Ws), conv(Ws, Cs).
number_after(_, _, N, D, T1, Cs, R) :-                         % "'90s"
    p('\'', T1, T2), word("s", T2, R), length(D, 4),
    en_year_words(N, Ws0), append(I, [L], Ws0), en_plural(L, LP), append(I, [LP], Ws), conv(Ws, Cs).
number_after(_, _, A, _, T1, Cs, R) :-                         % "3/4", "1/2"
    p(('/'), T1, T2), num(BD, T2, R), \+ ( p(('/'), R, R1), num(_, R1, _) ),
    number_chars(B, BD), A >= 1, B >= 2, B =< 100, A < B,
    en_frac_words(A, B, Ws), conv(Ws, Cs).
number_after(_, _, N, _, T1, Cs, R) :-                         % "2 1/2" -> "two and a half"
    sp(T1, T2), num(AD, T2, T3), p(('/'), T3, T4), num(BD, T4, R), number_chars(A, AD), number_chars(B, BD), A < B, B =< 16,
    en_card_words(N, false, NW), ( A =:= 1, B =:= 2 -> FW = ["a", "half"] ; A =:= 1, B =:= 4 -> FW = ["a", "quarter"] ; en_frac_words(A, B, FW) ),
    append([NW, ["and"], FW], Ws), conv(Ws, Cs).
number_after(O, Ctx, N, D, T1, Cs, R) :-                       % years: "in 1990", "1990 was"
    length(D, 4), N >= 1100, N =< 2099, ( T1 = [t(p, [(',')])|_] -> Ctx = ctx(_, _, PW0), year_prep(PW0) ; true ),
    year_context(Ctx, T1), \+ unit_after(O, int(D), T1, _, _),
    en_year_words(N, Ws), conv(Ws, Cs), R = T1.
number_after(_, _, N, _, T1, Cs, R) :-                         % "2x4", "1920x1080"
    word("x", T1, T2), num(BD, T2, R), number_chars(B, BD),
    en_card_words(N, false, AW), en_card_words(B, false, BW), append([AW, ["by"], BW], Ws), conv(Ws, Cs).
number_after(_, _, N, _, T1, Cs, R) :-                         % "5'10\"" feet and inches
    p('\'', T1, T2), num(ID, T2, T3), p('"', T3, R), number_chars(I, ID), I < 12,
    en_card_words(N, false, FW), en_card_words(I, false, IW), ( N =:= 1 -> F = "foot" ; F = "feet" ), ( I =:= 1 -> In = "inch" ; In = "inches" ),
    append([FW, [F], IW, [In]], Ws), conv(Ws, Cs).

year_prep(W) :- memberchk(W, ["in", "since", "from", "until", "till", "by", "of", "during", "before", "after", "around", "circa"]).
%  A four-digit number is a year after these words, at the start, before
%  a full stop or a comma, or before a verb-ish word; not before a plural noun.
year_context(ctx(_, _, PW), T1) :-
    (   memberchk(PW, ["in", "since", "from", "until", "till", "by", "of", "to", "year", "the", "during", "before", "after",
                       "around", "circa", "c", "early", "late", "mid", "between", "and", "through", "fall", "spring",
                       "summer", "winter", "ad", "bc", "was", "is", "in"]) -> true
    ;   PW == [] -> \+ ( next_word(T1, W), plural_noun(W) )
    ;   \+ ( next_word(T1, W), plural_noun(W) ), \+ next_tok(t(w, _), T1)
    ).
plural_noun(W) :- memberchk(W, ["people", "children", "men", "women", "feet", "teeth", "mice", "geese", "sheep", "fish", "staff", "police", "cattle"]), !.
plural_noun(W) :- append(_, "s", W), \+ memberchk(W, ["was", "is", "has", "as", "this", "its", "his", "us"]).

%  Units: "5 km", "1 mile", "3.5 kg", "100 km/h", "25°C", "50%"
unit_after(O, V, T1, Cs, R) :-
    osp(T1, T2), unit_chars(T2, U, R), en_unit(U, Sg, Pl),
    \+ R = [t(w, _)|_], \+ R = [t(n, _)|_],
    ( U == "s" -> T1 = [t(s, _)|_], \+ next_tok(t(w, _), R) ; true ),
    ( U == "m" ; U == "t" ; U == "h" ; U == "K" ; U == "x" ; U == "g" ; U == "L" ; U == "l" ; U == "V" ; U == "W" -> \+ R = [t(p, ['\''])|_] ; true ),
    number_words(O, V, NW),
    (   is_one(V) -> UW0 = Sg ; UW0 = Pl ),
    split_words(UW0, UW), append(NW, UW, Ws), conv(Ws, Cs).
unit_chars(T, U, R) :- unit_pieces(T, Ps, R), Ps \== [], append(Ps, U).
unit_pieces(T, [P|Ps], R) :- unit_piece(T, P, T1), !, ( unit_pieces(T1, Ps, R) -> true ; Ps = [], R = T1 ).
unit_piece([t(w, W)|R], W, R).
unit_piece([t(p, [C])|R], [C], R) :- memberchk(C, "²³°%/µ").
unit_piece([t(s, _), t(w, W)|R], [' '|W], R) :- memberchk(W, ["ft", "mi", "oz"]).

% ---- Roman numerals: "World War II", "Henry VIII", "Chapter IV" ------------------------------------------

r_roman(_, ctx(t(w, [P|PR]), true, PW), T, Cs, R) :-
    word(W, T, R), W = [_, _|_], en_roman(W, N), en_upper_letter(P), \+ R = [t(p, [('-')])|_],
    (   en_roman_cardinal_noun(PW) -> en_card_words(N, false, Ws)
    ;   PR \== [], \+ en_all_upper([P|PR]) -> en_ord_words(N, false, OW), Ws = ["the"|OW]
    ),
    conv(Ws, Cs).

% ---- signs, dashes, symbols -------------------------------------------------------------------------------

r_sign(Ctx, T, [c(SW, conv)], R) :-
    num_start(Ctx), \+ Ctx = ctx(t(w, _), false, _), \+ Ctx = ctx(t(n, _), _, _),
    p(S, T, R), memberchk(S-SW, [('-')-"minus", '−'-"minus", ('+')-"plus", '±'-"plus or minus"]), R = [t(n, _)|_].
r_dash(ctx(t(n, _), false, _), T, [c(" to ", conv)], R) :- p(D, T, R), memberchk(D, "-–—"), R = [t(n, _)|_].
r_dash(ctx(t(n, _), true, _), T, [c("to", conv)], R) :- p(D, T, R), memberchk(D, "–—"), R = [t(s, _), t(n, _)|_].
r_dash(ctx(t(w, W), false, _), T, [c(" ", space)], R) :- p(('-'), T, R), R = [t(n, _)|_], W = [_|_].
r_dash(ctx(t(n, _), false, _), T, [c(" to ", conv)], R) :- p((':'), T, R), R = [t(n, _)|_].

r_symbol(_, ctx(P, Sp, _), T, [c(W, conv)], R) :-
    p(S, T, R),
    (   en_symbol_word([S], W) -> true
    ;   Sp == true, P = t(n, _), R = [t(s, _), t(n, _)|_],
        memberchk(S-W, [('-')-"minus", ('/')-"divided by", ('*')-"times", ('^')-"to the power of", 'x'-"times"])
    ).
r_symbol(_, _, T, [c("number", conv)], R) :- p(('#'), T, R), R = [t(n, _)|_].
r_symbol(_, _, T, [c("hashtag", conv)], R) :- p(('#'), T, R), R = [t(w, _)|_].
r_symbol(_, _, T, [], R) :- p(S, T, R), memberchk(S, "™®").

% ---- abbreviations --------------------------------------------------------------------------------------------

r_abbreviation(O, Ctx, T, [c(Sp, conv)|Dot], R) :-
    en_opt(O, expand_abbreviations, true),
    T = [t(w, _)|_], \+ Ctx = ctx(t(w, _), false, _),
    take(T, 6, Raw),
    en_abbreviation(A, Sp, Cond), append(A, After, Raw), \+ ( After = [C|_], en_letter(C) ),
    tokens_of(A, T, R), ok(Cond, Ctx, R),
    (   last(A, ('.')), sentence_end(R), Cond \== before_name, \+ memberchk(A, ["Mr.", "Mrs.", "Ms.", "Prof.", "e.g.", "i.e.", "vs."])
    ->  Dot = [c(".", raw)] ; Dot = []
    ).
take(_, 0, []) :- !.
take([], _, []).
take([t(Ty, Cs)|Ts], N, Out) :- ( Ty == s -> Out = [] ; N1 is N - 1, take(Ts, N1, O1), append(Cs, O1, Out) ).
tokens_of([], T, T) :- !.
tokens_of(A, [t(_, Cs)|Ts], R) :- append(Cs, A1, A), tokens_of(A1, Ts, R).
ok(any, _, _).
ok(before_number, _, R) :- next_tok(t(n, _), R).
ok(before_name, _, R) :- next_tok(t(w, [U|_]), R), en_upper_letter(U).
ok(after_name, ctx(t(w, [U|_]), true, _), R) :-
    en_upper_letter(U), \+ ( next_tok(t(w, [N|_]), R), en_upper_letter(N) ).
sentence_end([]).
sentence_end([t(s, _)]).
sentence_end([t(s, _), t(w, [C|_])|_]) :- en_upper_letter(C).

% ---- acronyms ---------------------------------------------------------------------------------------------------

r_acronym(O, Ctx, T, [c(Out, conv)], R) :-
    word(W, T, R), en_all_upper(W), \+ Ctx = ctx(t(w, _), false, _),
    (   en_word_acronym(W, Sp) -> Out = Sp
    ;   en_opt(O, spell_acronyms, true),
        ( W = [_, _|_] -> true ; R = [t(n, _)|_] ; R = [t(p, [('-')]), t(n, _)|_] ; Ctx = ctx(t(n, _), false, _) ),
        \+ ( W = [_, _|_], en_roman(W, _), Ctx = ctx(t(w, _), true, _) ),
        W \== "I", W \== "A",
        ( R = [t(p, ['\'']), t(w, "s")|_] -> true ; true ),
        en_lower(W, L), letters(L, Out)
    ).
letters([C], [C]) :- !.
letters([C|Cs], [C, ' '|Out]) :- letters(Cs, Out).
