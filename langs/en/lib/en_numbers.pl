%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(en_numbers, [ en_card_words/3, en_ord_words/3, en_ordinal_of/2, en_year_words/2,
                        en_digit_words/2, en_decimal_words/3, en_frac_words/3, en_num_word/3,
                        en_cardinal//1, en_ordinal//1, en_year//1, en_roman/2, en_group_digits/2,
                        en_ord_suffix/2, en_plural/2 ]).
:- use_module(en_chars).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  English numbers: words are char lists, a number reads as a list of words.
    en_card_words(+N, +And, -Words): And = true gives "one hundred and five".
*/

ones(0, "zero"). ones(1, "one"). ones(2, "two"). ones(3, "three"). ones(4, "four").
ones(5, "five"). ones(6, "six"). ones(7, "seven"). ones(8, "eight"). ones(9, "nine").
ones(10, "ten"). ones(11, "eleven"). ones(12, "twelve"). ones(13, "thirteen"). ones(14, "fourteen").
ones(15, "fifteen"). ones(16, "sixteen"). ones(17, "seventeen"). ones(18, "eighteen"). ones(19, "nineteen").
tens(2, "twenty"). tens(3, "thirty"). tens(4, "forty"). tens(5, "fifty").
tens(6, "sixty"). tens(7, "seventy"). tens(8, "eighty"). tens(9, "ninety").
scale(1000000000000, "trillion"). scale(1000000000, "billion"). scale(1000000, "million"). scale(1000, "thousand").

en_card_words(0, _, ["zero"]) :- !.
en_card_words(N, And, Ws) :- N > 0, scales(N, And, Ws).
scales(N, And, Ws) :-
    (   scale(S, SW), N >= S
    ->  K is N // S, R is N mod S, below1000(K, And, KW), append(KW, [SW], W1),
        ( R =:= 0 -> W2 = [] ; R < 100, And == true -> below1000(R, false, W20), W2 = ["and"|W20] ; scales(R, And, W2) ),
        append(W1, W2, Ws)
    ;   below1000(N, And, Ws)
    ).
below1000(N, And, Ws) :-
    H is N // 100, R is N mod 100,
    ( H =:= 0 -> HW = [] ; ones(H, HO), HW = [HO, "hundred"] ),
    ( R =:= 0 -> RW = [] ; below100(R, RW0), ( H > 0, And == true -> RW = ["and"|RW0] ; RW = RW0 ) ),
    append(HW, RW, Ws).
below100(N, [W]) :- N < 20, !, ones(N, W).
below100(N, Ws) :- T is N // 10, U is N mod 10, tens(T, TW), ( U =:= 0 -> Ws = [TW] ; ones(U, UW), Ws = [TW, UW] ).

%  Ordinals: the last word becomes ordinal.
en_ord_words(N, And, Ws) :- en_card_words(N, And, Cs), append(I, [L], Cs), en_ordinal_of(L, O), append(I, [O], Ws).
en_ordinal_of(W, O) :- ord_irr(W, O), !.
en_ordinal_of(W, O) :- append(S, "y", W), !, append(S, "ieth", O).
en_ordinal_of(W, O) :- append(W, "th", O).
ord_irr("one", "first"). ord_irr("two", "second"). ord_irr("three", "third"). ord_irr("five", "fifth").
ord_irr("eight", "eighth"). ord_irr("nine", "ninth"). ord_irr("twelve", "twelfth"). ord_irr("zero", "zeroth").

%  "1st", "22nd", "13th"
en_ord_suffix(N, S) :-
    L2 is N mod 100, L1 is N mod 10,
    (   L2 >= 11, L2 =< 13 -> S = "th"
    ;   L1 =:= 1 -> S = "st" ; L1 =:= 2 -> S = "nd" ; L1 =:= 3 -> S = "rd" ; S = "th"
    ).

%  Years: 1990 "nineteen ninety", 1905 "nineteen oh five", 1900 "nineteen
%  hundred", 2000 "two thousand", 2005 "two thousand five", 2024 "twenty twenty four".
en_year_words(Y, Ws) :-
    H is Y // 100, L is Y mod 100,
    (   Y >= 2000, Y < 2010 -> en_card_words(Y, false, Ws)
    ;   Y < 1000 -> en_card_words(Y, false, Ws)
    ;   L =:= 0, H mod 10 =:= 0 -> en_card_words(Y, false, Ws)
    ;   below100(H, HW), ( L =:= 0 -> LW = ["hundred"] ; L < 10 -> ones(L, O), LW = ["oh", O] ; below100(L, LW) ),
        append(HW, LW, Ws)
    ).

en_digit_words([], []).
en_digit_words([D|Ds], [W|Ws]) :- number_chars(N, [D]), ones(N, W), en_digit_words(Ds, Ws).

%  "3.14" -> "three point one four"; ".5" -> "point five"
en_decimal_words(IDs, FDs, Ws) :-
    ( IDs == [] -> IW = [] ; number_chars(I, IDs), en_card_words(I, false, IW) ),
    en_digit_words(FDs, FW), append(IW, ["point"|FW], Ws).

%  "1/2" -> "one half", "3/4" -> "three quarters", "2/3" -> "two thirds", "5/8" -> "five eighths"
en_frac_words(A, B, Ws) :-
    en_card_words(A, false, AW),
    (   B =:= 2 -> BW = ["half"]
    ;   B =:= 4 -> BW = ["quarter"]
    ;   en_ord_words(B, false, BW)
    ),
    (   A =:= 1 -> BW2 = BW
    ;   append(I, [L], BW), en_plural(L, LP), append(I, [LP], BW2)
    ),
    append(AW, BW2, Ws).

en_plural(W, P) :- memberchk(W-P, ["foot"-"feet", "inch"-"inches", "half"-"halves", "century"-"centuries",
    "penny"-"pence", "man"-"men", "person"-"people", "child"-"children"]), !.
en_plural(W, P) :- append(S, "y", W), last(S, C), \+ en_vowel(C), !, append(S, "ies", P).
en_plural(W, P) :- ( append(_, "s", W) ; append(_, "x", W) ; append(_, "ch", W) ; append(_, "sh", W) ), !, append(W, "es", P).
en_plural(W, P) :- append(W, "s", P).

en_group_digits(Ds, Out) :- reverse(Ds, R), group3(R, G), reverse(G, Out).
group3([A, B, C, D|Rest], [A, B, C, (',')|Out]) :- !, group3([D|Rest], Out).
group3(Ds, Ds).

% ---- parsing -------------------------------------------------------------------------------

%  en_num_word(W, Value, Kind): Kind = one (0-9), teen (10-19), ten, hundred, scale
en_num_word(W, V, one) :- ones(V, W), V < 10.
en_num_word(W, V, teen) :- ones(V, W), V >= 10.
en_num_word(W, V, ten) :- tens(T, W), V is T * 10.
en_num_word("hundred", 100, hundred).
en_num_word(W, V, scale) :- scale(V, W).

%  "one hundred (and) twenty three thousand four hundred five", "a hundred"
en_cardinal(0) --> ["zero"].
en_cardinal(0) --> ["oh"].
en_cardinal(N) --> scaled(N, 1000000000000000), { N > 0 }.
scaled(N, Max) --> part(V, S, Max), rest(R, S), { N is V + R }.
rest(R, S) --> opt_and, scaled(R, S), !.
rest(0, _) --> [].
opt_and --> ["and"], !.
opt_and --> [].
part(V, S, Max) --> triple(K), [W], { scale(S, W), S < Max, V is K * S }.
part(V, 1, Max) --> { 1 < Max }, triple(V).
triple(N) --> hundreds(H), opt_and_if(H), below(T), { N is H + T, N > 0 }.
opt_and_if(H) --> { H > 0 }, ["and"], !.
opt_and_if(_) --> [].
hundreds(H) --> [W], { ones(D, W), D >= 1, D =< 9 }, ["hundred"], !, { H is D * 100 }.
hundreds(100) --> ["a", "hundred"], !.
hundreds(H) --> [W], { ones(D, W), D >= 10, D =< 19 }, ["hundred"], !, { H is D * 100 }.   % "fifteen hundred"
hundreds(0) --> [].
below(T) --> [W], { ones(T, W), T >= 10 }, !.
below(T) --> [W], { tens(D, W) }, !, ( [U], { ones(U1, U), U1 >= 1, U1 =< 9 } -> { T is D * 10 + U1 } ; { T is D * 10 } ).
below(T) --> [W], { ones(T, W), T >= 1, T =< 9 }, !.
below(0) --> [].

%  Ordinals: "twenty first" -> 21, "hundredth" -> 100
en_ordinal(N) --> prefix_card(P), [W], { ord_value(W, V), N is P + V }.
prefix_card(P) --> en_cardinal(P), !.
prefix_card(0) --> [].
ord_value(W, V) :- ord_irr(C, W), en_num_word(C, V, _), !.
ord_value(W, V) :- append(S, "ieth", W), append(S, "y", C), en_num_word(C, V, _), !.
ord_value(W, V) :- append(C, "th", W), en_num_word(C, V, _), !.

%  Years: "nineteen ninety" 1990, "nineteen oh five" 1905, "twenty twenty four" 2024,
%  "nineteen hundred" 1900, "two thousand five" (a cardinal) 2005.
en_year(Y) --> [W], { ones(H, W), H >= 10 ; tens(T, W), H is T * 10 }, year_low(L), { Y is H * 100 + L, Y >= 1000 }.
en_year(Y) --> [T, U], { tens(T1, T), ones(U1, U), U1 >= 1, U1 =< 9, H is T1 * 10 + U1 }, year_low(L), { Y is H * 100 + L }.
year_low(0) --> ["hundred"], !.
year_low(L) --> ["oh", W], { ones(L, W), L >= 1, L =< 9 }, !.
year_low(L) --> [W], { ones(L, W), L >= 10 }, !.
year_low(L) --> [W], { tens(T, W) }, ( [U], { ones(U1, U), U1 >= 1, U1 =< 9 } -> { L is T * 10 + U1 } ; { L is T * 10 } ).

% ---- Roman numerals ----------------------------------------------------------------------

en_roman(Cs, N) :- Cs = [_|_], rvals(Cs, Vs), rsum(Vs, N), N > 0, N < 4000, rwrite(N, W), W == Cs.
rvals([], []).
rvals([C|Cs], [V|Vs]) :- rval(C, V), rvals(Cs, Vs).
rval('I', 1). rval('V', 5). rval('X', 10). rval('L', 50). rval('C', 100). rval('D', 500). rval('M', 1000).
rsum([], 0).
rsum([V], V) :- !.
rsum([V, W|Vs], N) :- rsum([W|Vs], N0), ( V < W -> N is N0 - V ; N is N0 + V ).
rwrite(0, []) :- !.
rwrite(N, Cs) :-
    member(V-S, [1000-"M", 900-"CM", 500-"D", 400-"CD", 100-"C", 90-"XC", 50-"L", 40-"XL",
                 10-"X", 9-"IX", 5-"V", 4-"IV", 1-"I"]),
    N >= V, !, N1 is N - V, rwrite(N1, Rest), append(S, Rest, Cs).
