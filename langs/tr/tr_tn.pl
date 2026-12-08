%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(tr_tn, [ tr_normalize/3, tr_opt/3 ]).
:- use_module(lib/tr_chars).
:- use_module(lib/tr_numbers).
:- use_module(lib/tr_lexicon).
:- use_module(tr_tokens).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  Turkish text normalization: written text -> spoken words.

    tr_normalize(+Options, +Chars, -Chars)
    Options (Key=Value, defaults first):
      range_style     = plain | ile      "5-6 kişi" -> "beş altı" / "beş ile altı"
      letters         = speech | tdk     K, H in acronyms: "ka", "ha" / "ke", "he"
      currency_style  = short | full     "TL" -> "lira" / "Türk lirası"
      spell_acronyms  = true | false     "TBMM" -> "te be me me"
      expand_abbreviations = true | false
      foreign_words   = true | false     "Google'da" -> "gugılda" (tr_foreign/2 readings)
      vocabulary      = [Word-Reading, ...]  the caller's readings, checked first

    The text is cut into tokens (tr_tokens.pl); at every position the first
    rule that matches writes chunks c(Chars, Kind), Kind = conv (spoken
    words made here) | raw (copied) | space. Chunks are joined with a space
    added where two of them touch and one was converted ("G20" -> "ge yirmi").
*/

tr_opt(O, K, V) :- memberchk(K=V0, O), !, V = V0.
tr_opt(_, K, V) :- tr_opt_default(K, V).
tr_opt_default(range_style, plain).
tr_opt_default(letters, speech).
tr_opt_default(currency_style, short).
tr_opt_default(spell_acronyms, true).
tr_opt_default(expand_abbreviations, true).
tr_opt_default(foreign_words, true).
tr_opt_default(vocabulary, []).

tr_normalize(O, In0, Out) :-
    tr_clean_input(In0, In),
    tr_tokens(In, Toks),
    tn_go(O, ctx(start, true, []), Toks, Chunks),
    tn_join(Chunks, Out).

%  ctx(PrevToken, SpaceBefore, PrevWordLower)
tn_go(_, _, [], []).
tn_go(O, Ctx, Toks, Chunks) :-
    Toks = [_|_],
    (   tn_rule(O, Ctx, Toks, Cs, Rest) -> true
    ;   Toks = [T|Rest], T = t(Ty, Chars),
        ( Ty == s -> Cs = [c(Chars, space)] ; Cs = [c(Chars, raw)] )
    ),
    append(Cs, Chunks1, Chunks),
    tn_consumed(Toks, Rest, Used),
    tn_ctx(Ctx, Used, Ctx1),
    tn_go(O, Ctx1, Rest, Chunks1).

tn_consumed(Toks, Rest, Used) :- append(Used, Rest, Toks), !.

tn_ctx(Ctx, Used, Ctx1) :-
    (   append(_, [t(s, _)], Used) -> Ctx = ctx(P, _, W), Ctx1 = ctx(P, true, W)
    ;   last(Used, T),
        ( T = t(w, C) -> tr_lower(C, W) ; Ctx = ctx(_, _, W0), ( T = t(p, _) -> W = W0 ; W = [] ) ),
        Ctx1 = ctx(T, false, W)
    ).

% ---------------------------------------------------------------------------
% Joining
% ---------------------------------------------------------------------------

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
tn_alnum(C) :- ( tr_letter(C) -> true ; tr_digit(C) ).

conv(Words, [c(Cs, conv)]) :- tr_join(" ", Words, Cs).

% ---------------------------------------------------------------------------
% Token helpers
% ---------------------------------------------------------------------------

p(C, [t(p, [C])|R], R).
sp([t(s, _)|R], R).
num(D, [t(n, D)|R], R).
word(W, [t(w, W)|R], R).

%  An apostrophe suffix: "'te", "’den".
suffix(S, [t(p, [A]), t(w, S)|R], R) :- tr_apostrophe(A), tr_lower(S, S).
opt_suffix(S, T, R) :- ( suffix(S, T, R) -> true ; S = [], R = T ).

%  The token after optional space.
next_tok(T, Toks) :- ( Toks = [t(s, _), T|_] -> true ; Toks = [T|_] ).

% ---------------------------------------------------------------------------
% Written numbers: int(Digits) | dec(IntDigits, FracDigits)
% ---------------------------------------------------------------------------

%  "1.250.000", "1.250,50", "3,5", "42"
w_number(V, T0, R) :-
    num(D1, T0, T1),
    (   w_groups(G, T1, T2), G \== [], length(D1, L1), L1 =< 3, \+ ( p(('.'), T2, T3), num(_, T3, _) )
    ->  append([D1|G], ID), T4 = T2
    ;   ID = D1, T4 = T1
    ),
    (   p((','), T4, T5), num(F, T5, R) -> V = dec(ID, F)
    ;   V = int(ID), R = T4
    ).
w_groups([G|Gs], T0, R) :- p(('.'), T0, T1), num(G, T1, T2), length(G, 3), !, ( w_groups(Gs, T2, R) -> true ; Gs = [], R = T2 ).

%  Spoken words of a written number.
number_words(int(D), Ws) :- !,
    length(D, L),
    (   D = ['0', _|_] -> tr_digits_reading(D, Ws)
    ;   L >= 16 -> digit_by_digit(D, Ws)
    ;   tr_digits_value(D, N), tr_cardinal_words(N, Ws)
    ).
number_words(dec(I, F), Ws) :- tr_decimal_words(I, F, Ws).
number_words(vf(none, F), Ws) :- !, vulgar(F, Alone, _), Ws = Alone.
number_words(vf(D, F), Ws) :- number_words(int(D), IW), vulgar(F, _, After), append(IW, After, Ws).
number_words(frac(1, 2), ["yarım"]) :- !.
number_words(frac(1, 4), ["çeyrek"]) :- !.
number_words(frac(A, B), Ws) :-
    tr_cardinal_words(B, BW0), tr_attach(BW0, "DA", BW1), harmonize_da(BW1, BW),
    tr_cardinal_words(A, AW), append(BW, AW, Ws).

%  vulgar(Char, AloneWords, AfterAWholeNumberWords)
vulgar('½', ["yarım"], ["buçuk"]).
vulgar('¼', ["çeyrek"], ["tam", "dörtte", "bir"]).
vulgar('¾', ["dörtte", "üç"], ["tam", "dörtte", "üç"]).
vulgar('⅓', ["üçte", "bir"], ["tam", "üçte", "bir"]).
vulgar('⅔', ["üçte", "iki"], ["tam", "üçte", "iki"]).
vulgar('⅛', ["sekizde", "bir"], ["tam", "sekizde", "bir"]).
digit_by_digit([], []).
digit_by_digit([D|Ds], [W|Ws]) :- number_chars(N, [D]), tr_digit_word(N, W), digit_by_digit(Ds, Ws).

value_int(int(D), N) :- tr_digits_value(D, N).

% ---------------------------------------------------------------------------
% Rules
% ---------------------------------------------------------------------------

tn_rule(O, Ctx, T, Cs, R) :- tn_rule_(O, Ctx, T, Cs, R), !.

tn_rule_(O, Ctx, T, Cs, R) :- r_vocabulary(O, Ctx, T, Cs, R).
tn_rule_(_, Ctx, T, Cs, R) :- r_url(Ctx, T, Cs, R).
tn_rule_(_, Ctx, T, Cs, R) :- r_iban(Ctx, T, Cs, R).
tn_rule_(_, Ctx, T, Cs, R) :- r_card(Ctx, T, Cs, R).
tn_rule_(_, Ctx, T, Cs, R) :- r_phone(Ctx, T, Cs, R).
tn_rule_(_, Ctx, T, Cs, R) :- r_date(Ctx, T, Cs, R).
tn_rule_(_, Ctx, T, Cs, R) :- r_time(Ctx, T, Cs, R).
tn_rule_(O, Ctx, T, Cs, R) :- r_percent(O, Ctx, T, Cs, R).
tn_rule_(O, Ctx, T, Cs, R) :- r_currency_before(O, Ctx, T, Cs, R).
tn_rule_(_, Ctx, T, Cs, R) :- r_ordinal(Ctx, T, Cs, R).
tn_rule_(_, Ctx, T, Cs, R) :- r_roman(Ctx, T, Cs, R).
tn_rule_(O, Ctx, T, Cs, R) :- r_number(O, Ctx, T, Cs, R).
tn_rule_(O, Ctx, T, Cs, R) :- r_sign(O, Ctx, T, Cs, R).
tn_rule_(O, Ctx, T, Cs, R) :- r_dash(O, Ctx, T, Cs, R).
tn_rule_(O, Ctx, T, Cs, R) :- r_abbreviation(O, Ctx, T, Cs, R).
tn_rule_(O, Ctx, T, Cs, R) :- r_currency_after_scale(O, Ctx, T, Cs, R).
tn_rule_(O, Ctx, T, Cs, R) :- r_foreign(O, Ctx, T, Cs, R).
tn_rule_(O, Ctx, T, Cs, R) :- r_acronym(O, Ctx, T, Cs, R).
tn_rule_(_, Ctx, T, Cs, R) :- r_symbol(Ctx, T, Cs, R).

%  A number may start here: not glued to a preceding word or number ("A4"
%  is fine: letters then digits).
num_start(ctx(P, Sp, _)) :- ( Sp == true -> true ; P == start -> true ; P = t(w, _) -> true ; P = t(p, [C]), \+ memberchk(C, ".,") ).

% ---- e-mail and web addresses -------------------------------------------------

r_url(_, T0, Cs, R) :-
    T0 = [t(w, _)|_],
    (   T0 = [t(w, Pr), t(p, [(':')]), t(p, [('/')]), t(p, [('/')])|T], memberchk(Pr, ["http", "https", "HTTP", "HTTPS"]) -> true
    ;   T = T0
    ),
    T = [t(w, _)|_],
    url_parts(T, Parts, R), Parts = [_, _|_],
    url_ok(Parts),
    url_words(Parts, Ws), conv(Ws, Cs).

%  Parts: w(Chars) | sep(Word)
url_parts(T, [w(W)|Ps], R) :-
    ( T = [t(w, W)|T1] ; T = [t(n, W)|T1] ), !,
    (   T1 = [t(p, [S]), Nx|T2], url_sep(S, SW), ( Nx = t(w, _) ; Nx = t(n, _) )
    ->  Ps = [sep(SW)|Ps1], url_parts([Nx|T2], Ps1, R)
    ;   Ps = [], R = T1
    ).
url_sep(('.'), "nokta").
url_sep(('@'), "et").
url_sep('_', "alt çizgi").
url_sep(('-'), "tire").
url_sep(('/'), "slaş").

url_ok(Parts) :-
    (   memberchk(sep("et"), Parts) -> true
    ;   url_host(Parts, Host), last(Host, w(Tld0)), tr_lower(Tld0, Tld),
        memberchk(Tld, ["com", "net", "org", "tr", "gov", "edu", "io", "info", "biz", "de", "uk", "eu", "ai", "app", "dev", "co", "me", "tv"]),
        Host = [w(First), _|_], \+ tr_all_digits_(First)
    ).
%  The part before the first slash.
url_host(Parts, Host) :- ( append(Host, [sep("slaş")|_], Parts) -> true ; Host = Parts ).
tr_all_digits_([D]) :- tr_digit(D).
tr_all_digits_([D|Ds]) :- tr_digit(D), tr_all_digits_(Ds).

url_words([], []).
url_words([w(W)|Ps], Ws) :- !,
    (   tr_all_digits_(W) -> number_words(int(W), NW), append(NW, Ws1, Ws)
    ;   tr_lower(W, L), Ws = [L|Ws1]
    ),
    url_words(Ps, Ws1).
url_words([sep(S)|Ps], [S|Ws]) :- url_words(Ps, Ws).

% ---- IBAN and card numbers ------------------------------------------------------

%  "TR12 0006 4000 0011 2345 6789 01": the letters, the check digits as a
%  number, then each group digit by digit.
r_iban(_, T, Cs, R) :-
    word(CC, T, T1), CC = [A, B], tr_upper_letter(A), tr_upper_letter(B),
    num(CD, T1, T2), length(CD, 2),
    digit_groups(T2, Gs, R), length(Gs, NG), NG >= 4,
    maplist(letter_word(speech), CC, LWs0), append(LWs0, LWs),
    number_words(int(CD), CW), maplist(digit_by_digit, Gs, GWs), append(GWs, GW),
    append([LWs, CW, GW], Ws), conv(Ws, Cs).
%  "4543 1234 5678 9012": four groups of four, digit by digit.
r_card(Ctx, T, Cs, R) :-
    num_start(Ctx),
    num(G1, T, T1), length(G1, 4), digit_groups(T1, Gs, R), length(Gs, 3),
    maplist(len4, Gs),
    maplist(digit_by_digit, [G1|Gs], GWs), append(GWs, Ws), conv(Ws, Cs).
len4(G) :- length(G, 4).
digit_groups(T, [G|Gs], R) :-
    sp(T, T1), num(G, T1, T2), length(G, L), L >= 2, L =< 4,
    ( digit_groups(T2, Gs, R) -> true ; Gs = [], R = T2 ).

% ---- phone numbers -----------------------------------------------------------

%  "0532 123 45 67", "+90 532 123 45 67", "(0212) 555 12 34", "0532-123-45-67",
%  "05321234567"
r_phone(Ctx, T, Cs, R) :-
    num_start(Ctx),
    (   p(('+'), T, T1), num("90", T1, T2), sp(T2, T3) -> Pre = ["artı", "doksan"], N0 = 0
    ;   T3 = T, Pre = [], N0 = 0
    ),
    phone_groups(T3, Gs, R0), N0 == 0,
    append(Gs, Ds), length(Ds, L),
    (   Pre == [] -> ( Ds = ['0'|_], L =:= 11 ; Ds = [D1|_], D1 \== '0', L =:= 10, length(Gs, NG), NG >= 4 )
    ;   L =:= 10
    ),
    opt_suffix(S, R0, R),
    maplist(tr_digits_reading, Gs, GWs), append(GWs, Ws0), append(Pre, Ws0, Ws1),
    tr_attach(Ws1, S, Ws), conv(Ws, Cs).

phone_groups(T, Gs, R) :-
    (   p('(', T, T1), num(G1, T1, T2), p(')', T2, T3), sp(T3, T4)
    ->  phone_rest(T4, Gs1, R), Gs = [G1|Gs1]
    ;   num(G1, T, T1), length(G1, L1),
        (   L1 =:= 11, G1 = ['0', '5'|_] -> R = T1, split_phone(G1, Gs)
        ;   L1 >= 3, L1 =< 4, phone_sep(T1, T2), phone_rest(T2, Gs1, R), Gs = [G1|Gs1]
        )
    ).
phone_rest(T, [G|Gs], R) :-
    num(G, T, T1), length(G, L), L >= 2, L =< 4,
    ( phone_sep(T1, T2), T2 = [t(n, _)|_], phone_rest(T2, Gs, R) -> true ; Gs = [], R = T1 ).
phone_sep(T, R) :- ( sp(T, R) -> true ; p(('-'), T, R) ).
split_phone(D, [A, B, C, E]) :- append(A, R1, D), length(A, 4), append(B, R2, R1), length(B, 3), append(C, E, R2), length(C, 2).

% ---- dates ----------------------------------------------------------------------

%  "15.03.2024", "15/03/2024", "1.9.1977'de"
r_date(Ctx, T, Cs, R) :-
    num_start(Ctx),
    num(DD, T, T1), p(S, T1, T2), memberchk(S, "./"), num(MM, T2, T3), p(S, T3, T4), num(YY, T4, T5),
    length(DD, LD), LD =< 2, length(MM, LM), LM =< 2, length(YY, LY), memberchk(LY, [2, 4]),
    tr_digits_value(DD, D), tr_digits_value(MM, M), D >= 1, D =< 31, M >= 1, M =< 12,
    \+ ( p(S, T5, T6), num(_, T6, _) ),
    opt_suffix(Suf, T5, R),
    tr_cardinal_words(D, DW), tr_month(M, MW), tr_digits_value(YY, Y), tr_cardinal_words(Y, YW0),
    tr_attach(YW0, Suf, YW), append([DW, [MW], YW], Ws), conv(Ws, Cs).

%  "2024-03-15": read day, month, year
r_date(Ctx, T, Cs, R) :-
    num_start(Ctx),
    num(YY, T, T1), length(YY, 4), p(S, T1, T2), memberchk(S, "-/."), num(MM, T2, T3), length(MM, 2),
    p(S, T3, T4), num(DD, T4, T5), length(DD, 2),
    tr_digits_value(DD, D), tr_digits_value(MM, M), D >= 1, D =< 31, M >= 1, M =< 12,
    \+ ( p(S, T5, T6), num(_, T6, _) ),
    opt_suffix(Suf, T5, R),
    tr_cardinal_words(D, DW), tr_month(M, MW), tr_digits_value(YY, Y), tr_cardinal_words(Y, YW0),
    tr_attach(YW0, Suf, YW), append([DW, [MW], YW], Ws), conv(Ws, Cs).

% ---- times ----------------------------------------------------------------------

%  "14:30", "09:05'te", "saat 14.30", "14:30:15"
r_time(ctx(P, Sp, PW), T, Cs, R) :-
    num_start(ctx(P, Sp, PW)),
    num(HH, T, T1), p(S, T1, T2), memberchk(S, ":."), num(MM, T2, T3),
    length(HH, LH), LH =< 2, length(MM, 2),
    tr_digits_value(HH, H), tr_digits_value(MM, M), H =< 24, M =< 59,
    (   p(S, T3, T4), num(SS, T4, T5), length(SS, 2) -> true ; SS = [], T5 = T3 ),
    \+ ( p(S, T5, T6), num(_, T6, _) ), \+ ( p((','), T5, T6), num(_, T6, _) ),
    opt_suffix(Suf, T5, R),
    (   S == (':') -> true
    ;   PW == "saat" -> true
    ;   Suf \== [] -> true
    ;   next_tok(t(p, [('-')]), T5) -> true
    ;   next_tok(t(p, ['–']), T5) -> true
    ;   ( memberchk(MM, ["00", "15", "30", "45"]) ; HH = ['0', _] ),       % "13.00", "09.10"
        \+ ( ( sp(T5, T6) -> true ; T6 = T5 ), unit_chars(T6, U, _), ( tr_unit(U, _, _) ; tr_currency(U, _, _, _) ) )
    ),
    tr_cardinal_words(H, HW),
    ( M =:= 0, SS == [] -> MW = [] ; tr_digits_reading(MM, MW) ),
    ( SS == [] -> SW = [] ; tr_digits_reading(SS, SW) ),
    append([HW, MW, SW], Ws0), tr_attach(Ws0, Suf, Ws), conv(Ws, Cs).

% ---- percent ----------------------------------------------------------------------

%  "%15", "%3,5'lik", "‰5", "15%"
r_percent(_, Ctx, T, Cs, R) :-
    num_start(Ctx),
    p(Sym, T, T1), percent_word(Sym, PW),
    w_number(V, T1, T2), opt_suffix(Suf, T2, R),
    number_words(V, Ws0), tr_attach(Ws0, Suf, Ws), conv([PW|Ws], Cs).
r_percent(_, Ctx, T, Cs, R) :-
    num_start(Ctx),
    w_number(V, T, T1), p(Sym, T1, T2), percent_word(Sym, PW), opt_suffix(Suf, T2, R),
    number_words(V, Ws0), tr_attach(Ws0, Suf, Ws), conv([PW|Ws], Cs).
percent_word('%', "yüzde").
percent_word('‰', "binde").

% ---- money ------------------------------------------------------------------------

%  "$100", "₺1.500", "€3,5 milyon", "$100'ü"
r_currency_before(O, Ctx, T, Cs, R) :-
    num_start(Ctx),
    p(Sym, T, T1), tr_currency([Sym], Name0, Sub, symbol),
    w_number(V, T1, T2),
    (   sp(T2, T3), word(SW, T3, T4), tr_scale_or_bin(SW) -> Scale = [SW], T5 = T4 ; Scale = [], T5 = T2 ),
    opt_suffix(Suf, T5, R),
    currency_name(O, Name0, Suf, Name),
    money_words(V, Scale, Name, Sub, Suf, Ws), conv(Ws, Cs).

tr_scale_or_bin(W) :- memberchk(W, ["bin", "milyon", "milyar", "trilyon"]).

currency_name(O, "lira", [], "Türk lirası") :- tr_opt(O, currency_style, full), !.
currency_name(_, N, _, N).

%  V Scale Name [Sub]: "on iki lira elli kuruş"; the suffix goes on the last word.
money_words(V, Scale, Name, Sub, Suf, Ws) :-
    (   Scale == [], V = dec(I, F), Sub \== [], length(F, LF), LF =< 2
    ->  ( LF =:= 1 -> append(F, "0", F2) ; F2 = F ),
        tr_digits_value(I, IN), tr_cardinal_words(IN, IW), tr_digits_value(F2, FN),
        (   FN =:= 0 -> append(IW, [Name], Ws0)
        ;   tr_cardinal_words(FN, FW), append([IW, [Name], FW, [Sub]], Ws0)
        )
    ;   number_words(V, NW), append([NW, Scale, [Name]], Ws0)
    ),
    attach_reharmonized(Ws0, Suf, Ws).

%  The suffix written after a symbol or code goes onto the spoken word.
attach_reharmonized(Ws, [], Ws) :- !.
attach_reharmonized(Ws0, Suf, Ws) :-
    append(Init, [Last], Ws0), tr_reharmonize(Last, Suf, S), append(Last, S, L2), append(Init, [L2], Ws).

% ---- ordinals ---------------------------------------------------------------------

%  "21. yüzyıl", "1. Dünya Savaşı", "3'üncü", "1'inci", "2'ncisi"
r_ordinal(Ctx, T, Cs, R) :-
    num_start(Ctx),
    num(D, T, T1), p(('.'), T1, R),
    \+ ( R = [t(n, _)|_] ),
    R = [t(s, _), t(w, [C|W])|_],
    (   tr_lower_letter(C) -> true
    ;   tr_ordinal_noun([C|W]) -> true
    ;   Ctx = ctx(start, _, _)
    ),
    tr_digits_value(D, N), N > 0, tr_ordinal_words(N, Ws), conv(Ws, Cs).
r_ordinal(Ctx, T, Cs, R) :-
    num_start(Ctx),
    num(D, T, T1), suffix(S, T1, R),
    ordinal_suffix(S, Rest),
    tr_digits_value(D, N), tr_ordinal_words(N, Ws0),
    append(Init, [Last], Ws0), append(Last, Rest, L2), append(Init, [L2], Ws), conv(Ws, Cs).

r_ordinal(Ctx, T, Cs, R) :-                                  % "1.'ye" -> "birinciye"
    num_start(Ctx),
    num(D, T, T1), p(('.'), T1, T2), suffix(S, T2, R),
    tr_digits_value(D, N), N > 0, tr_ordinal_words(N, Ws0),
    append(Init, [Last], Ws0), append(Last, S, L2), append(Init, [L2], Ws), conv(Ws, Cs).

%  "inci", "üncü", "ncı", "nci" + more endings
ordinal_suffix(S, Rest) :-
    ( S = [V, n, c, I|Rest], memberchk(V, "ıiuü") ; S = [n, c, I|Rest] ), memberchk(I, "ıiuü"), !.

%  "XXI. yüzyıl", "II. Dünya Savaşı", "IV. Murat"; "Faz II" (no dot) -> "faz iki"
r_roman(_, T, Cs, R) :-
    word(W, T, T1), tr_roman(W, N), p(('.'), T1, R),
    R = [t(s, _), t(w, _)|_],
    tr_ordinal_words(N, Ws), conv(Ws, Cs).
r_roman(ctx(t(w, _), true, _), T, Cs, R) :-
    word(W, T, R), W = [_, _|_], roman_ivx(W), tr_roman(W, N),
    \+ R = [t(p, [('.')])|_], \+ ( R = [t(p, [A])|_], tr_apostrophe(A) ),
    tr_cardinal_words(N, Ws), conv(Ws, Cs).
roman_ivx([]).
roman_ivx([C|Cs]) :- memberchk(C, "IVX"), roman_ivx(Cs).

% ---- numbers with what follows them ---------------------------------------------

%  "1½", "2¼ kg", "½": a vulgar fraction, alone or after a whole number.
r_number(O, Ctx, T, Cs, R) :-
    num_start(Ctx),
    (   num(D, T, T1), T1 = [t(p, [F])|T2], vulgar(F, _, _) -> V = vf(D, F)
    ;   T = [t(p, [F])|T2], vulgar(F, _, _), V = vf(none, F)
    ),
    (   unit_after(O, V, T2, Cs, R) -> true
    ;   opt_suffix(Suf, T2, R), number_words(V, Ws0), tr_attach(Ws0, Suf, Ws), conv(Ws, Cs)
    ).
r_number(O, Ctx, T, Cs, R) :-
    num_start(Ctx),
    w_number(V, T, T1),
    \+ ( p(('.'), T1, T2), num(_, T2, _) ),                      % "1.2.3", IP: below
    (   fraction(V, T1, Cs, R) -> true
    ;   unit_after(O, V, T1, Cs, R) -> true
    ;   opt_suffix(Suf, T1, R), number_words(V, Ws0), tr_attach(Ws0, Suf, Ws), conv(Ws, Cs)
    ).
%  "2.5 kg": a decimal point before a unit or currency.
r_number(O, Ctx, T, Cs, R) :-
    num_start(Ctx),
    num(D, T, T1), p(('.'), T1, T2), num(F, T2, T3), length(F, LF), LF =< 2,
    \+ ( p(('.'), T3, T4), num(_, T4, _) ),
    unit_after(O, dec(D, F), T3, Cs, R).
%  "1.2.3", "192.168.1.1": parts read one by one with "nokta"; "3.5" too.
r_number(_, Ctx, T, Cs, R) :-
    num_start(Ctx),
    num(D, T, T1), dotted(T1, Ds, R0), Ds \== [],
    opt_suffix(Suf, R0, R),
    maplist(int_words, [D|Ds], Wss),
    dotted_join(Wss, Ws0), tr_attach(Ws0, Suf, Ws), conv(Ws, Cs).
int_words(D, W) :- number_words(int(D), W).
dotted(T, [D|Ds], R) :- p(('.'), T, T1), num(D, T1, T2), !, ( dotted(T2, Ds, R) -> true ; Ds = [], R = T2 ).
dotted_join([W], W).
dotted_join([W|Ws], Out) :- Ws \== [], dotted_join(Ws, Rest), append(W, ["nokta"|Rest], Out).

%  "1/2 kg" -> "yarım kilogram", "1/4 litre" -> "çeyrek litre"
fraction(int(AD), T1, Cs, R) :-
    p(('/'), T1, T2), num(BD, T2, T3), \+ ( p(('/'), T3, T4), num(_, T4, _) ),
    tr_digits_value(AD, A), tr_digits_value(BD, B), A < B,
    (   unit_after([], frac(A, B), T3, Cs, R) -> true
    ;   memberchk(A/B, [1/2, 1/4]), sp(T3, T4), word(W, T4, _), tr_lower(W, L), measure_word(L)
    ->  number_words(frac(A, B), Ws), conv(Ws, Cs), R = T3
    ).
%  "3/4" -> "dörtte üç", "1/2'si" -> "ikide biri"
fraction(int(AD), T1, Cs, R) :-
    p(('/'), T1, T2), num(BD, T2, T3), \+ ( p(('/'), T3, T4), num(_, T4, _) ),
    tr_digits_value(AD, A), tr_digits_value(BD, B), B >= 2, B =< 1000, A >= 1, A < 1000,
    AD \= ['0'|_], BD \= ['0'|_],
    opt_suffix(Suf, T3, R),
    (   A < B
    ->  tr_cardinal_words(B, BW0), tr_attach(BW0, "DA", BW1), harmonize_da(BW1, BW),
        tr_cardinal_words(A, AW0), tr_attach(AW0, Suf, AW), append(BW, AW, Ws)
    ;   tr_cardinal_words(A, AW), tr_cardinal_words(B, BW0), tr_attach(BW0, Suf, BW),
        append(AW, ["bölü"|BW], Ws)
    ),
    conv(Ws, Cs).
%  Nouns that "yarım"/"çeyrek" go with: units written out, and measures.
measure_word(L) :- tr_unit(_, L, _), !.
measure_word(L) :- memberchk(L, ["saat", "gün", "bardak", "kaşık", "ekmek", "kilo", "porsiyon", "dakika", "ay", "yıl", "fincan", "su", "çay"]).
harmonize_da(Ws0, Ws) :-
    append(Init, [L0], Ws0), append(Stem, "DA", L0), tr_harmonize(Stem, ['D', 'A'], S),
    append(Stem, S, L), append(Init, [L], Ws).

%  Units and currencies after the number: "5 km", "100 km/sa", "25 °C",
%  "12,50 TL", "5 km'den", "3 m²".
unit_after(O, V, T1, Cs, R) :-
    ( sp(T1, T2) -> true ; T2 = T1 ),
    unit_chars(T2, U, T3), U \== [],
    \+ ( T3 = [t(w, _)|_] ), \+ ( T3 = [t(n, _)|_] ),
    opt_suffix(Suf, T3, R),
    number_words(V, NW),
    (   tr_currency(U, Name0, Sub, _)
    ->  currency_name(O, Name0, Suf, Name), money_words(V, [], Name, Sub, Suf, Ws)
    ;   append(UN, [('/')|Per], U), tr_unit(UN, US, _), tr_per(Per, PerW)
    ->  tr_split_spaces(US, USW), append([[PerW], NW, USW], Ws0), attach_reharmonized(Ws0, Suf, Ws)
    ;   tr_unit(U, "metre", _), V = dec(I, F), length(F, 2), F \== "00", length(I, 1)
    ->  number_words(int(I), IW), tr_digits_reading(F, FW0), tr_attach(FW0, Suf, FW),   % "1,80 m" -> "bir metre seksen"
        append([IW, ["metre"], FW], Ws)
    ;   tr_unit(U, US, Kind), unit_spacing_ok(T1, T2, U, Kind)
    ->  tr_split_spaces(US, USW), append(NW, USW, Ws0), attach_reharmonized(Ws0, Suf, Ws)
    ),
    conv(Ws, Cs).

%  Single-letter units need the number right before them ("5 m", "5m").
unit_spacing_ok(_, _, _, _).

%  The characters of a unit: letters, ², ³, °, µ, /, and digits right after
%  letters ("m2", "km2").
unit_chars(T, U, R) :-
    unit_piece(T, P, T1), !,
    ( unit_chars(T1, U1, R) -> append(P, U1, U) ; U = P, R = T1 ).
unit_piece([t(w, W)|R], W, R).
unit_piece([t(p, [C])|R], [C], R) :- memberchk(C, "²³°µμ/℃₺$€£¥₽₼").
unit_piece([t(n, D)|R], D, R) :- memberchk(D, ["2", "3"]).

% ---- signs, ranges, operators -----------------------------------------------------

%  "-5", "−5", "+3" (a sign that starts a number)
r_sign(_, Ctx, T, [c(SW, conv)], R) :-
    num_start(Ctx), \+ Ctx = ctx(t(w, _), false, _),
    p(S, T, R), memberchk(S-SW, [('-')-"eksi", '−'-"eksi", ('+')-"artı", '±'-"artı eksi"]),
    R = [t(n, _)|_].

%  A dash between numbers: "5-6 kişi", "2023–2024", "14.00-16.00"
r_dash(O, ctx(t(n, _), false, _), T, [c(Sep, Kind)], R) :-
    p(D, T, R), memberchk(D, "-–—"), R = [t(n, _)|_],
    ( tr_opt(O, range_style, ile) -> Sep = " ile ", Kind = conv ; Sep = " ", Kind = space ).
r_dash(O, ctx(t(n, _), true, _), T, [c(Sep, Kind)|Sp], R) :-
    p(D, T, R0), memberchk(D, "–—"), sp(R0, R), R = [t(n, _)|_],
    ( tr_opt(O, range_style, ile) -> Sep = "ile", Kind = conv, Sp = [c(" ", space)] ; Sep = "", Kind = space, Sp = [] ).
%  "Dolar/TL", "Çankaya/Ankara": a slash between words is a pause.
r_dash(_, ctx(t(w, _), false, _), T, [c(" ", space)], R) :-
    p(('/'), T, R), R = [t(w, _)|_].
%  "3:1" (a score or ratio, not a time): read as two numbers.
r_dash(_, ctx(t(n, _), false, _), T, [c(" ", space)], R) :-
    p((':'), T, R), R = [t(n, _)|_].
%  "F-16", "COVID-19": the hyphen after letters is not read.
r_dash(_, ctx(t(w, W), false, _), T, [c(" ", space)], R) :-
    p(('-'), T, R), R = [t(n, _)|_], tr_all_upper(W).

%  "#gündem" -> "heştek gündem"; "™", "®" are not read; "©" -> "telif hakkı"
r_symbol(_, T, [c("heştek", conv)], R) :- p(('#'), T, R), R = [t(w, _)|_].
r_symbol(_, T, [], R) :- p(S, T, R), memberchk(S, "™®").
r_symbol(_, T, [c("telif hakkı", conv)], R) :- p('©', T, R).
%  "2 + 2 = 4", "3 x 4", "10 / 2"
r_symbol(ctx(P, Sp, _), T, Cs, R) :-
    p(S, T, R),
    (   tr_symbol_word([S], W) -> true
    ;   Sp == true, P = t(n, _), R = [t(s, _), t(n, _)|_],
        memberchk(S-W, [('-')-"eksi", ('/')-"bölü", ('*')-"çarpı", (':')-"bölü", '–'-"eksi"])
    ),
    ( S == ('@') -> R = [t(s, _)|_] ; true ),
    Cs = [c(W, conv)].
r_symbol(ctx(t(n, _), _, _), T, [c("çarpı", conv)], R) :-
    word("x", T, R), R = [t(n, _)|_].
r_symbol(ctx(t(n, _), true, _), T, [c("çarpı", conv)], R) :-
    word("x", T, R), R = [t(s, _), t(n, _)|_].

% ---- abbreviations ----------------------------------------------------------------

r_abbreviation(O, Ctx, T, Cs, R) :-
    tr_opt(O, expand_abbreviations, true),
    T = [t(w, _)|_], Ctx \= ctx(t(w, _), false, _), Ctx \= ctx(t(n, _), false, _),
    abbr_take(T, 8, Raw),
    tr_abbreviation(A, Sp), append(A, After, Raw),
    \+ ( After = [C|_], tr_letter(C) ),
    abbr_tokens(A, T, R),
    abbr_context(A, Ctx, R),
    (   memberchk(A, ["vb.", "vs.", "vd."]), abbr_sentence_end(R) -> append(Sp, ".", Out) ; Out = Sp ),
    Cs = [c(Out, conv)].

abbr_take(_, 0, []) :- !.
abbr_take([], _, []).
abbr_take([t(Ty, Cs)|Ts], N, Out) :-
    ( Ty == s -> Out = [] ; N1 is N - 1, abbr_take(Ts, N1, Out1), append(Cs, Out1, Out) ).
abbr_tokens([], T, T) :- !.
abbr_tokens(A, [t(_, Cs)|Ts], R) :- append(Cs, A1, A), abbr_tokens(A1, Ts, R).

abbr_context(A, _, R) :- memberchk(A, ["s.", "No.", "no.", "Nu."]), !, next_tok(t(n, _), R).
abbr_context(A, Ctx, _) :- memberchk(A, ["dk.", "sn."]), !, Ctx = ctx(t(n, _), true, _).
abbr_context("Sn.", _, R) :- !, next_tok(t(w, [C|_]), R), tr_upper_letter(C).
abbr_context(_, _, _).
abbr_sentence_end([]).
abbr_sentence_end([t(s, _)]).
abbr_sentence_end([t(s, _), t(w, [C|_])|_]) :- tr_upper_letter(C).

% ---- money after a scale word: "5 milyon TL", "2 bin dolar" stays ---------------------

r_currency_after_scale(O, ctx(_, true, PW), T, Cs, R) :-
    tr_scale_or_bin(PW),
    ( word(U, T, T1) ; p(C, T, T1), U = [C] ),
    tr_currency(U, Name0, _, _),
    \+ ( T1 = [t(w, _)|_] ),
    opt_suffix(Suf, T1, R),
    currency_name(O, Name0, Suf, Name),
    attach_reharmonized([Name], Suf, Ws), conv(Ws, Cs).

% ---- the caller's vocabulary and foreign words --------------------------------------

%  vocabulary=[Word-Reading]: matched case-insensitively on whole words.
r_vocabulary(O, Ctx, T, Cs, R) :-
    tr_opt(O, vocabulary, Voc), Voc \== [],
    \+ Ctx = ctx(t(w, _), false, _),
    word(W, T, T1), \+ T1 = [t(n, _)|_], tr_lower(W, L0), foreign_key(L0, L),
    member(K0-Sp, Voc), tr_lower(K0, K1), foreign_key(K1, L), !,
    opt_suffix(Suf, T1, R), append(Sp, Suf, Out), Cs = [c(Out, conv)].

%  "Google'da" -> "gugılda", "WhatsApp" -> "vatsap"
r_foreign(O, Ctx, T, Cs, R) :-
    tr_opt(O, foreign_words, true),
    \+ Ctx = ctx(t(w, _), false, _),
    word(W, T, T1), \+ T1 = [t(n, _)|_], \+ T1 = [t(w, _)|_],
    tr_lower(W, L0), foreign_key(L0, L), tr_foreign(L, Sp),
    opt_suffix(Suf, T1, R), append(Sp, Suf, Out), Cs = [c(Out, conv)].
%  Latin I is i in foreign words: "Instagram" lowercases to "ınstagram" in Turkish.
foreign_key([], []).
foreign_key([C|Cs], [D|Ds]) :- ( C == 'ı' -> D = i ; D = C ), foreign_key(Cs, Ds).

% ---- acronyms -----------------------------------------------------------------------

%  "TBMM'de" -> "te be me mede", "NATO'ya" -> "Nato'ya", "G20" -> "ge" + number
r_acronym(O, Ctx, T, Cs, R) :-
    word(W, T, T1), tr_all_upper(W),
    \+ Ctx = ctx(t(w, _), false, _),
    ( W = [_] , Ctx = ctx(t(n, _), false, _) -> true ; true ),
    (   tr_word_acronym(W, Sp)
    ->  opt_suffix(Suf, T1, R),
        ( Suf == [] -> Out = Sp ; append([Sp, "'", Suf], Out) ),
        Cs = [c(Out, conv)]
    ;   tr_opt(O, spell_acronyms, true),
        ( W = [_, _|_] -> true ; T1 = [t(n, _)|_] ; T1 = [t(p, [('-')]), t(n, _)|_] ; Ctx = ctx(t(n, _), false, _) ),
        \+ ( W = [_, _|_], roman_ivx(W), tr_roman(W, _), T1 = [t(p, [('.')])|_] ),
        opt_suffix(Suf, T1, R),
        tr_opt(O, letters, LS),
        maplist(letter_word(LS), W, LWs0), append(LWs0, LWs),
        tr_attach_plain(LWs, Suf, Ws), conv(Ws, Cs)
    ).

letter_word(LS, C, Ws) :-
    ( tr_letter_name(C, Sp, Tdk) -> true ; tr_lower_char(C, L), Sp = [L], Tdk = Sp ),
    ( LS == tdk -> N = Tdk ; N = Sp ), tr_split_spaces(N, Ws).

tr_attach_plain(Ws, [], Ws) :- !.
tr_attach_plain(Ws0, Suf, Ws) :- append(Init, [L], Ws0), append(L, Suf, L2), append(Init, [L2], Ws).
