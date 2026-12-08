%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(en_itn, [ en_itn/3 ]).
:- use_module(lib/en_chars).
:- use_module(lib/en_numbers).
:- use_module(lib/en_lexicon).
:- use_module(en_tn).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  English inverse normalization: spoken words -> written text.

    en_itn(+Options, +Chars, -Chars). Options: asr, fillers(drop),
    punctuate(true), asr_vocabulary(Words).

    Generators propose written forms for the next words, longest first; a
    proposal is taken when TN reads it back (with the word before and after
    it) as the same words. ASR proposals ("half past three", "quarter to
    five", digit runs with "oh" and "double") are taken as they are.

    Single number words below ten stay words unless a unit, currency or
    counted noun follows ("one of them", "three kids" stay; "three dollars"
    -> "$3"); "one" alone is always a word.
*/

en_itn(Opts, In0, Out) :-
    en_clean_input(In0, In),
    ( memberchk(asr, Opts) -> Mode = m(asr, Opts) ; Mode = m(strict, Opts) ),
    items(In, Items0),
    ( memberchk(fillers(drop), Opts) -> drop_fillers(Items0, Items1) ; Items1 = Items0 ),
    ( Mode = m(asr, _), memberchk(asr_vocabulary(V), Opts) -> vocab_keys(V, VK), repair(Items1, VK, Items) ; Items = Items1 ),
    go(Mode, [], Items, Parts),
    append(Parts, Out1), dedot(Out1, Out0),
    ( memberchk(punctuate(true), Opts) -> punctuate(Out0, Out) ; Out = Out0 ).

dedot([], []).
dedot([('.'), ('.'), ('.')|Cs], [('.'), ('.'), ('.')|Os]) :- !, dedot(Cs, Os).
dedot([('.'), ('.')|Cs], Os) :- !, dedot([('.')|Cs], Os).
dedot([C|Cs], [C|Os]) :- dedot(Cs, Os).

% ---- items: words split at hyphens ("twenty-one") ------------------------------------------

items([], []).
items([C|Cs], [I|Is]) :-
    (   word_char(C, Cs) -> iword([C|Cs], W, Rest), en_lower(W, K), I = w(W, K)
    ;   sep([C|Cs], S, Rest), I = sep(S)
    ),
    items(Rest, Is).
word_char(C, _) :- en_letter(C), !.
word_char(C, _) :- en_digit(C), !.
word_char(C, [N|_]) :- memberchk(C, "$€£#"), ( en_digit(N) ; en_letter(N) ), !.
iword([C|Cs], [C|W], Rest) :- ( en_letter(C) ; en_digit(C) ; memberchk(C, "$€£#%") ), !, more(Cs, W, Rest).
more([C|Cs], [C|W], Rest) :- ( en_letter(C) ; en_digit(C) ; C == '%' ), !, more(Cs, W, Rest).
more([S, C|Cs], [S, C|W], Rest) :- memberchk(S, ".,:/'"), ( en_letter(C) ; en_digit(C) ), !, more(Cs, W, Rest).
more(Cs, [], Cs).
sep([C|Cs], [C|S], Rest) :- ( Cs = [N|R1], \+ word_char(N, R1) -> sep(Cs, S, Rest) ; S = [], Rest = Cs ).
joiner(S) :- ( spaces(S) -> true ; S == "-" -> true ; S = [(',')|Sp], spaces(Sp) ).
spaces([C]) :- en_space(C).
spaces([C|Cs]) :- en_space(C), spaces(Cs).

drop_fillers([], []).
drop_fillers([w(_, K)|Is], Out) :- en_filler(K), !,
    ( Is = [sep(S)|Is1], spaces(S) -> drop_fillers(Is1, Out) ; Is = [sep([(','), ' '])|Is1] -> drop_fillers(Is1, Out) ; drop_fillers(Is, Out) ).
drop_fillers([I|Is], [I|Os]) :- drop_fillers(Is, Os).

% ---- the walk --------------------------------------------------------------------------------

go(_, _, [], []).
go(Mode, Prev, [sep(S)|Is], [S|Ps]) :- !, go(Mode, Prev, Is, Ps).
go(Mode, Prev, Is, [Out|Ps]) :-
    run(Is, Ks),
    cands(Mode, Prev, Ks, Cands),
    (   member(c(Len, W0, Kind), Cands), length(Span, Len), append(Span, _, Ks),
        next_key(Is, Len, Next), accept(Kind, Prev, Span, Next, W0)
    ->  Is = [w(O1, _)|_], keep_case(O1, W0, Out)
    ;   Is = [w(O, _)|_], Len = 1, Out = O
    ),
    drop(Len, Is, Rest),
    length(Used, Len), append(Used, _, Ks), reverse(Used, UR), append(UR, Prev, Prev1),
    go(Mode, Prev1, Rest, Ps).

keep_case([C|_], [L|Ws], [U|Ws]) :- en_upper_letter(C), en_lower_letter(L), !, en_upper_char(L, U).
keep_case(_, W, W).

run([w(_, K)|Is], [K|Ks]) :- ( Is = [sep(S), w(_, _)|_], joiner(S) -> Is = [_|Is1], run(Is1, Ks) ; Ks = [] ).
drop(0, Is, Is) :- !.
drop(1, [w(_, _)|Is], Is) :- !.
drop(N, [w(_, _), sep(_)|Is], Rest) :- N1 is N - 1, drop(N1, Is, Rest).
next_key(Is, Len, Next) :- drop(Len, Is, Rest), ( Rest = [sep(S), w(_, K)|_], spaces(S) -> Next = K ; Next = none ).

accept(t, _, _, _, _) :- !.
accept(c, Prev, Span, Next, W) :- readback(Prev, Span, Next, W).

readback(Prev, Span, Next, W) :-
    ( Prev = [P|_], \+ en_all_digits(P) -> Pre = [P] ; Pre = [] ),
    ( Next == none -> Post = [] ; Post = [Next] ),
    append([Pre, Span, Post], Want),
    ( Pre = [P1] -> append(P1, " ", PS) ; PS = [] ),
    ( Post = [N1] -> append(" ", N1, NS) ; NS = [] ),
    append([PS, W, NS], In),
    member(O, [[], [and_style=uk], [date_order=dmy]]),
    catch(en_normalize(O, In, Spoken), _, fail),
    words(Spoken, Got0), a_one(Want, Want0), ampm(Got0, Got), ampm(Want0, Want1), Got == Want1, !.
%  "pm" and "p m" compare equal (recognizers write either).
ampm([], []).
ampm(["pm"|Ws], ["p", "m"|Os]) :- !, ampm(Ws, Os).
ampm(["am"|Ws], ["a", "m"|Os]) :- !, ampm(Ws, Os).
ampm([W|Ws], [W|Os]) :- ampm(Ws, Os).
%  "a hundred" is read back as "one hundred".
a_one([], []).
a_one(["a", S|Ws], ["one", S|Os]) :- memberchk(S, ["hundred", "thousand", "million", "billion"]), !, a_one(Ws, Os).
a_one([D|Ws], Os) :- en_all_digits(D), length(D, L), L =< 6, number_chars(N, D), !,     % recognizer digits: "5 dollars"
    en_card_words(N, false, NW), a_one(Ws, Os1), append(NW, Os1, Os).
a_one([W|Ws], [W|Os]) :- a_one(Ws, Os).
words(Cs, Ws) :- en_split_spaces(Cs, Ws0), keys(Ws0, Ws).
keys([], []).
keys([W|Ws], Ks) :- en_lower(W, K0), strip(K0, K1), hyphens(K1, Parts), keys(Ws, Ks1), append(Parts, Ks1, Ks).
hyphens(K, Parts) :- ( K == [] -> Parts = [] ; append(A, [('-')|B], K), A \== [], B \== [] -> hyphens(B, PB), Parts = [A|PB] ; Parts = [K] ).
strip(K0, K) :- sf(K0, K1), reverse(K1, R1), sf(R1, R2), reverse(R2, K).
sf([C|Cs], K) :- memberchk(C, ".,;:!?\"()"), !, sf(Cs, K).
sf(Cs, Cs).

cands(Mode, Prev, Ks, Cands) :-
    findall(L-c(L, W, K), ( cand(Mode, Prev, Ks, L, W, K), L >= 1 ), Ps0),
    neg(Ps0, N0), keysort(N0, N1), neg(N1, Ps), findall(C, member(_-C, Ps), Cands).
neg([], []).
neg([K-V|T], [K1-V|T1]) :- K1 is -K, neg(T, T1).
len(Ks, Rest, L) :- length(Ks, A), length(Rest, B), L is A - B.

% ---- quantities ------------------------------------------------------------------------------

card(Ks, N, Rest) :-
    findall(RL-s(N0, R0), ( prefix(Ks, 14, Pre, R0), phrase(en_cardinal(N0), Pre), \+ Pre = ["oh"], length(R0, RL) ), L0),
    keysort(L0, L1), member(_-s(N, Rest), L1).
card(["a", S|Rest], N, Rest) :- memberchk(S-N, ["hundred"-100, "thousand"-1000, "million"-1000000, "billion"-1000000000]).
card([D|Rest], N, Rest) :- en_all_digits(D), number_chars(N, D).
card([D, S|Rest], N, Rest) :- en_all_digits(D), number_chars(K, D), en_num_word(S, Sc, scale), N is K * Sc.
prefix(Ks, Max, [W|Pre], Rest) :-
    Max > 0, Ks = [W|Ks1], ( en_num_word(W, _, _) ; memberchk(W, ["a", "and", "hundred", "oh"]) ),
    M1 is Max - 1, ( Pre = [], Rest = Ks1 ; prefix(Ks1, M1, Pre, Rest) ).

qty(Ks, Q, dec, Rest) :-                                   % "three point one four", "point five"
    ( Ks = ["point"|R1] -> IC = "0" ; card(Ks, I, ["point"|R1]), number_chars(I, IC) ),
    digits(R1, Ds, Rest), Ds \== [], append(IC, [('.')|Ds], Q).
qty(Ks, Q, Kind, Rest) :-
    card(Ks, N, Rest), \+ Rest = ["point"|_], written(N, Ks, Rest, Q, Kind).
qty([D|Rest], D, dec, Rest) :- append(A, [('.')|B], D), en_all_digits(A), en_all_digits(B).
digits([K|Ks], [D|Ds], Rest) :-
    digit(K, D), ( digits(Ks, Ds, Rest) -> true ; Ds = [], Rest = Ks ).
digit("oh", '0') :- !.
digit(K, D) :- en_num_word(K, V, one), number_chars(V, [D]).
digit("zero", '0').

%  "two million" -> "2 million"; 10,000 and more with commas.
en_group_digits4([A|R], [A, (',')|R]).
written(N, Ks, Rest, Q, Kind) :-
    append(Span, Rest, Ks), last(Span, L),
    (   en_num_word(L, S, scale), S >= 1000000, N mod S =:= 0, K is N // S, K < 1000
    ->  number_chars(K, KC), append([KC, " ", L], Q), Kind = scaled(N)
    ;   number_chars(N, NC), Kind = int(N),
        (   N >= 10000 -> en_group_digits(NC, Q)
        ;   Q = NC
        ;   N >= 1000, en_group_digits4(NC, Q)                    % "1,992": a quantity, where "1992" would be a year
        )
    ).

% ---- generators ------------------------------------------------------------------------------

cand(m(asr, _), Prev, Ks, L, W, t) :- asr_cand(Prev, Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_url(Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_phone(Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_date(Ks, L, W).
cand(_, Prev, Ks, L, W, c) :- \+ Prev = ["at"|_], g_year(Ks, L, W).                 % "since twenty ten" is a year, "at twenty ten" a time
cand(_, Prev, Ks, L, W, c) :- g_time(Prev, Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_money(Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_unit(Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_ordinal(Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_fraction(Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_math(Ks, L, W).
cand(_, Prev, Ks, L, W, c) :- g_range(Prev, Ks, L, W).
cand(_, Prev, Ks, L, W, c) :- g_signed(Prev, Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_height(Ks, L, W).
cand(_, Prev, Ks, L, W, c) :- g_plain(Prev, Ks, L, W).
cand(_, _, Ks, L, W, c) :- g_acronym(Ks, L, W).

g_plain(Prev, Ks, L, W) :-
    qty(Ks, W, Kind, Rest), len(Ks, Rest, L), \+ ( L =:= 1, Ks = [K|_], en_all_digits(K) ),
    \+ Ks = ["a"|_], \+ Ks = ["oh"|_],
    ( Kind == dec -> true ; plain_ok(Prev, Ks, L, Rest) ).
plain_ok(_, _, L, _) :- L >= 2, !.
plain_ok(Prev, [W|_], 1, Rest) :-
    en_num_word(W, V, _),
    (   W == "one" -> Rest = [N|_], en_counted(N), \+ N == "of"
    ;   V < 10 -> ( Rest = [N|_], en_counted(N) -> true ; context(Prev) )
    ;   true
    ).
context([P|_]) :- memberchk(P, ["number", "page", "chapter", "room", "gate", "level", "floor", "channel", "route", "exit", "platform", "minus", "plus"]).

% ---- e-mail and web: "john at example dot com" -> "john@example.com" ----------------------------

g_url(Ks, L, W) :-
    url_part(Ks, P1, R1), url_rest(R1, Ps, Rest), Ps = [_|_],
    (   append(_, [s('@')-_|After], Ps) -> memberchk(s('.')-_, After)
    ;   memberchk(s('.')-_, Ps)
    ),
    url_text([P1|Ps], W), len(Ks, Rest, L).
url_rest(Ks, [s(C)-P|Ps], Rest) :-
    url_sep(Ks, C, R1), url_part(R1, P, R2), !, ( url_rest(R2, Ps, Rest) -> true ; Ps = [], Rest = R2 ).
url_sep(["dot"|R], ('.'), R).
url_sep(["at"|R], ('@'), R).
url_sep(["underscore"|R], '_', R).
url_sep(["dash"|R], ('-'), R).
url_sep(["slash"|R], ('/'), R).
url_part(["w", "w", "w"|R], "www", R) :- !.
url_part([P|R], P, R) :- P = [C|_], en_letter(C), \+ url_sep([P], _, _), \+ en_num_word(P, _, _).
url_text([P], P).
url_text([P, s(C)-Q|Ps], W) :- url_text([Q|Ps], W1), append([P, [C], W1], W).

% ---- phones: ten digits -> "(555) 123-4567" ---------------------------------------------------

g_phone(Ks, L, W) :-
    digits(Ks, Ds, Rest), length(Ds, N),
    (   N =:= 10 -> append([A, B, C], Ds), length(A, 3), length(B, 3), append([["("], A, [")", " "], B, ["-"], C], W0), flat(W0, W)
    ;   N =:= 7 -> append(A, B, Ds), length(A, 3), append([A, "-", B], W)
    ;   N =:= 11, Ds = ['1'|D10] -> append([A, B, C], D10), length(A, 3), length(B, 3), append(["1-", A, "-", B, "-", C], W)
    ),
    len(Ks, Rest, L).
flat(Xs, W) :- maplist(listify, Xs, Ls), append(Ls, W).
listify(X, L) :- ( atom(X) -> atom_chars(X, L) ; L = X ).

% ---- dates: "march fifteenth twenty twenty four" -> "March 15, 2024" ------------------------------

g_date([MW|Ks], L, W) :-
    month_key(MW, M), phrase(en_ordinal(D), Ks, R1), D >= 1, D =< 31, \+ R1 = ["of"|_],
    number_chars(D, DC),
    (   year_words(R1, Y, Rest) -> number_chars(Y, YC), append([M, " ", DC, ", ", YC], W)
    ;   Rest = R1, append([M, " ", DC], W)
    ),
    len([MW|Ks], Rest, L).
g_date(["the"|Ks], L, W) :-
    phrase(en_ordinal(D), Ks, ["of", MW|R1]), month_key(MW, M), D >= 1, D =< 31,
    number_chars(D, DC),
    (   year_words(R1, Y, Rest) -> number_chars(Y, YC), append([DC, " ", M, " ", YC], W)
    ;   Rest = R1, append([DC, " ", M], W)
    ),
    len(["the"|Ks], Rest, L).
month_key(K, M) :- en_month(_, M, _), en_lower(M, K), !.
year_words(Ks, Y, Rest) :-
    findall(RL-s(Y0, R0), ( prefix(Ks, 5, Pre, R0), ( phrase(en_year(Y0), Pre) ; phrase(en_cardinal(Y0), Pre) ), Y0 >= 1000, Y0 =< 2200, length(R0, RL) ), L0),
    keysort(L0, [_-s(Y, Rest)|_]).

%  Years: "in nineteen ninety" -> "in 1990"; decades "nineteen nineties" -> "1990s"
g_year(Ks, L, W) :- year_words(Ks, Y, Rest), number_chars(Y, W), len(Ks, Rest, L).
g_year(Ks, L, W) :-
    append(Pre, [Pl|Rest], Ks), length(Pre, LP), LP >= 1, LP =< 3, plural_of(Pl, S), en_num_word(S, _, _),
    append(Pre, [S], Y0), ( phrase(en_year(Y), Y0) ; phrase(en_cardinal(Y), Y0), Y >= 1000 ), Y mod 10 =:= 0, !,
    number_chars(Y, YC), append(YC, "s", W), len(Ks, Rest, L).
plural_of(P, S) :- ( append(B, "ies", P) -> append(B, "y", S) ; append(S, "s", P) ).

% ---- times ------------------------------------------------------------------------------------------

g_time(Prev, Ks, L, W) :-
    card(Ks, H, R1), H =< 24, H >= 0, R1 \== Ks,
    (   R1 = ["o'clock"|Rest] -> number_chars(H, HC), append(HC, ":00", W)
    ;   minutes(R1, MC, R2), ( itn_ampm(R2, AP, Rest) -> true ; time_prev(Prev), AP = [], Rest = R2 ),
        number_chars(H, HC), append([HC, ":", MC, AP], W)
    ;   itn_ampm(R1, AP, Rest), number_chars(H, HC), append(HC, AP, W)
    ),
    len(Ks, Rest, L).
minutes(["oh", D|R], ['0', C], R) :- en_num_word(D, V, one), V >= 1, number_chars(V, [C]).
minutes(Ks, MC, R) :- card(Ks, M, R), M >= 10, M =< 59, number_chars(M, MC).
itn_ampm(["a", "m"|R], " a.m.", R).
itn_ampm(["p", "m"|R], " p.m.", R).
itn_ampm(["am"|R], " a.m.", R).
itn_ampm(["pm"|R], " p.m.", R).
time_prev([P|_]) :- memberchk(P, ["at", "by", "until", "till", "from", "since", "around", "before", "after", "to"]).

% ---- money: "five dollars" -> "$5", "one dollar and fifty cents" -> "$1.50" ------------------------

g_money(Ks, L, W) :-
    qty(Ks, Q, Kind, [CW|R1]), currency_word(CW, Sym, Sub),
    (   Kind = int(_), ( R1 = ["and"|R2] ; R2 = R1 ), card(R2, C, [SW|Rest]), C >= 1, C =< 99, memberchk(SW, Sub)
    ->  ( C < 10 -> CC = ['0'|CC0], number_chars(C, CC0) ; number_chars(C, CC) ), append([Q, ".", CC], Q2)
    ;   Rest = R1, Q2 = Q
    ),
    append(Sym, Q2, W), len(Ks, Rest, L).
g_money(Ks, L, W) :-                                        % "fifty cents" -> "$0.50"
    card(Ks, C, [CW|Rest]), memberchk(CW, ["cents", "cent"]), C >= 1, C =< 99,
    ( C < 10 -> CC = ['0'|CC0], number_chars(C, CC0) ; number_chars(C, CC) ), append("$0.", CC, W), len(Ks, Rest, L).
g_money(Ks, L, W) :-                                        % "five million dollars" -> "$5 million"
    qty(Ks, Q, _, [S, CW|Rest]), memberchk(S, ["thousand", "million", "billion", "trillion"]),
    currency_word(CW, Sym, _), append([Sym, Q, " ", S], W), len(Ks, Rest, L).
currency_word(W, "$", ["cents", "cent"]) :- memberchk(W, ["dollars", "dollar"]).
currency_word(W, "€", ["cents", "cent"]) :- memberchk(W, ["euros", "euro"]).
currency_word(W, "£", ["pence", "penny"]) :- memberchk(W, ["pounds", "pound"]), fail.     % "pounds": weight (lb) by default

% ---- units: "five kilograms" -> "5 kg", "twenty five degrees celsius" -> "25°C" ---------------------

g_unit(Ks0, L, W) :-
    ( Ks0 = ["minus"|Ks] -> Sign = "-" ; Ks = Ks0, Sign = [] ),
    qty(Ks, Q0, _, R1), unit_spoken(R1, Wr, Rest),
    ( Sign == [] -> true ; Wr = ['°'|_] ),
    append(Sign, Q0, Q),
    ( Wr = ['°'|_] -> append(Q, Wr, W) ; Wr = ['%'] -> append(Q, Wr, W) ; append([Q, " ", Wr], W) ),
    len(Ks0, Rest, L).
unit_spoken(Ks, Wr, Rest) :-
    findall(N-(Wr0-R0), ( unit_entry(Wr0, Words), append(Words, R0, Ks), length(Words, N0), N is -N0 ), L0),
    keysort(L0, [_-(Wr-Rest)|_]).
unit_entry(Wr, Words) :-
    member(Wr, ["km", "m", "cm", "mm", "mi", "ft", "kg", "g", "mg", "lb", "oz", "l", "ml", "gal", "°C", "°F", "°",
                "%", "KB", "MB", "GB", "TB", "kW", "W", "kWh", "V", "Hz", "kHz", "MHz", "GHz", "mph", "km/h",
                "sq ft", "m²", "km²", "ha", "kcal", "dB", "mAh"]),
    en_unit(Wr, Sg, Pl), ( F = Pl ; F = Sg ), en_lower(F, FL), en_split_spaces(FL, Words).

% ---- ordinals, fractions, arithmetic, ranges --------------------------------------------------------

g_ordinal(Ks, L, W) :-
    phrase(en_ordinal(N), Ks, Rest), len(Ks, Rest, L), ( L >= 2 -> true ; N >= 10 -> true ; Rest = [NW|_], ord_noun(NW) ),
    en_ord_suffix(N, S), number_chars(N, NC), append(NC, S, W).
%  Nouns after which a small ordinal is written in digits: "2nd floor", "3rd place".
ord_noun(W) :- memberchk(W, ["floor", "floors", "place", "grade", "century", "edition", "anniversary", "round", "lap",
    "row", "gate", "platform", "quarter", "level", "season", "episode", "chapter", "birthday", "street", "avenue"]).
g_fraction(Ks, L, W) :-
    card(Ks, A, [DW|Rest]), A >= 1, frac_denom(DW, B), B > A,
    number_chars(A, AC), number_chars(B, BC), append([AC, "/", BC], W), len(Ks, Rest, L).
g_fraction(Ks, L, W) :-                                     % "two and a half" -> "2 1/2"
    card(Ks, N, ["and", "a", H|Rest]), memberchk(H-F, ["half"-"1/2", "quarter"-"1/4"]),
    number_chars(N, NC), append([NC, " ", F], W), len(Ks, Rest, L).
frac_denom(W, 2) :- memberchk(W, ["half", "halves"]), !.
frac_denom(W, 4) :- memberchk(W, ["quarter", "quarters"]), !.
frac_denom(W, B) :- ( plural_of(W, S) ; S = W ), phrase(en_ordinal(B), [S]), B >= 3, !.
g_math(Ks, L, W) :-
    card(Ks, A, [OpW|R1]), memberchk(OpW-Op, ["plus"-"+", "minus"-"-", "times"-"×", "divided"-"/"]),
    ( OpW == "divided" -> R1 = ["by"|R2] ; R2 = R1 ),
    card(R2, B, R3), number_chars(A, AC), number_chars(B, BC), append([AC, " ", Op, " ", BC], W0),
    ( R3 = ["equals"|R4], card(R4, C, Rest) -> number_chars(C, CC), append([W0, " = ", CC], W) ; W = W0, Rest = R3 ),
    len(Ks, Rest, L).
g_range(Prev, Ks, L, W) :-
    card(Ks, A, ["to"|R1]), card(R1, B, R2), B > A,
    (   unit_spoken(R2, Wr, Rest) -> number_chars(A, AC), number_chars(B, BC), append([AC, "-", BC, " ", Wr], W)
    ;   ( R2 = [N|_], en_counted(N) ; Prev = [P|_], memberchk(P, ["pages", "page", "chapters", "ages", "aged", "between", "from", "verses", "items", "steps"]) )
    ->  Rest = R2, number_chars(A, AC), number_chars(B, BC), append([AC, "-", BC], W)
    ),
    len(Ks, Rest, L).
g_signed([P|_], ["minus"|Ks], L, W) :- \+ en_num_word(P, _, _), qty(Ks, Q, _, Rest), W = [('-')|Q], len(["minus"|Ks], Rest, L).
g_signed([], ["minus"|Ks], L, W) :- qty(Ks, Q, _, Rest), W = [('-')|Q], len(["minus"|Ks], Rest, L).
g_height(Ks, L, W) :-                                       % "six feet two inches" -> 6'2"
    card(Ks, F, [FW|R1]), memberchk(FW, ["feet", "foot"]), card(R1, I, [IW|Rest]), memberchk(IW, ["inches", "inch"]), I < 12,
    number_chars(F, FC), number_chars(I, IC), append([FC, "'", IC, "\""], W), len(Ks, Rest, L).

% ---- acronyms -------------------------------------------------------------------------------------------------

g_acronym(Ks, L, W) :- letters(Ks, Ls, Rest), Ls = [_, _|_], en_lower(W, Ls), upper(Ls, W), en_known_acronym(W), len(Ks, Rest, L).
g_acronym([K|_], 1, W) :- en_word_acronym(W, K), en_all_upper(W).
letters([[C]|Ks], [C|Cs], Rest) :- en_lower_letter(C), ( Ks = [_|_], letters(Ks, Cs, Rest) ; Cs = [], Rest = Ks ).
upper([], []).
upper([C|Cs], [U|Us]) :- en_upper_char(C, U), upper(Cs, Us).

% ---------------------------------------------------------------------------------------------------------------
% ASR
% ---------------------------------------------------------------------------------------------------------------

asr_cand(_, Ks, L, W) :- clock(Ks, L, W).
asr_cand(_, Ks, L, W) :- digit_run(Ks, L, W).

%  "half past three" -> "3:30", "quarter to five" -> "4:45", "ten past six" -> "6:10"
clock(Ks, L, W) :-
    (   Ks = ["half", "past"|R1] -> M0 = 30, Dir = past
    ;   Ks = ["quarter", P|R1], memberchk(P-Dir, ["past"-past, "to"-to, "after"-past, "till"-to]) -> M0 = 15
    ;   ( Ks = ["a", "quarter", P|R1], memberchk(P-Dir, ["past"-past, "to"-to]) ) -> M0 = 15
    ;   card(Ks, M0, R0), M0 >= 1, M0 =< 29, ( R0 = [MW|R0b], memberchk(MW, ["minutes", "minute"]) -> true ; R0b = R0 ),
        R0b = [P|R1], memberchk(P-Dir, ["past"-past, "to"-to, "after"-past, "till"-to])
    ),
    card(R1, H0, R2), H0 >= 1, H0 =< 12,
    ( Dir == past -> H = H0, M = M0 ; H is (H0 + 10) mod 12 + 1, M is 60 - M0 ),
    ( itn_ampm(R2, AP, Rest) -> true ; AP = [], Rest = R2 ),
    number_chars(H, HC), ( M < 10 -> MC = ['0'|MC0], number_chars(M, MC0) ; number_chars(M, MC) ),
    append([HC, ":", MC, AP], W), len(Ks, Rest, L).

%  Digit by digit with "oh", "double", "triple": seven or more digits.
digit_run(Ks, L, W) :-
    drun(Ks, Ds, Rest), length(Ds, N), N >= 7,
    (   N =:= 10 -> append([A, B, C], Ds), length(A, 3), length(B, 3), append([["("], A, [")", " "], B, ["-"], C], W0), flat(W0, W)
    ;   W = Ds
    ),
    len(Ks, Rest, L).
drun(Ks, Ds, Rest) :-
    (   Ks = [M, K|R1], memberchk(M-T, ["double"-2, "triple"-3]), digit(K, D) -> length(D0, T), maplist(=(D), D0)
    ;   Ks = [K|R1], digit(K, D) -> D0 = [D]
    ),
    !, ( drun(R1, D1, Rest) -> true ; D1 = [], Rest = R1 ), append(D0, D1, Ds).

% ---- repair and punctuation ---------------------------------------------------------------------------------------

vocab_keys([], []).
vocab_keys([W|Ws], [K-W|Ks]) :- en_lower(W, K), vocab_keys(Ws, Ks).
repair([], _, []).
repair([w(O, K)|Is], V, [w(O1, K1)|Os]) :- !,
    ( memberchk(K-O1, V) -> K1 = K ; vocab_fix(K, V, K1-O1) -> true ; O1 = O, K1 = K ), repair(Is, V, Os).
repair([I|Is], V, [I|Os]) :- repair(Is, V, Os).
vocab_fix(K, V, Fixed) :-
    length(K, LK), LK >= 4, ( LK >= 8 -> Max = 2 ; Max = 1 ),
    findall(D-(W-O), ( member(W-O, V), length(W, LW), abs(LW - LK) =< Max, dist(K, W, Max, D) ), Ds),
    keysort(Ds, [D1-Fixed|More]), \+ More = [D1-_|_].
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
    en_split_spaces(Out0, Ws), en_join(" ", Ws, O1),
    (   O1 == [] -> Out = []
    ;   O1 = [C|Cs], ( en_lower_letter(C) -> en_upper_char(C, U) ; U = C ), last(O1, L),
        ( memberchk(L, ".!?") -> End = [] ; question(Ws) -> End = "?" ; End = "." ),
        append([U|Cs], End, Out1), cap_i(Out1, Out)
    ).
question([F0|_]) :- en_lower(F0, F),
    memberchk(F, ["what", "who", "whom", "whose", "where", "when", "why", "how", "which", "do", "does", "did",
                  "is", "are", "was", "were", "can", "could", "will", "would", "should", "shall", "may", "might",
                  "have", "has", "had", "am", "isn't", "aren't", "don't", "doesn't", "didn't", "won't", "can't"]).
%  " i " -> " I "
cap_i([], []).
cap_i([' ', i, C|Cs], [' ', 'I', C|Os]) :- \+ en_letter(C), !, cap_i([C|Cs], Os).
cap_i([C|Cs], [C|Os]) :- cap_i(Cs, Os).
