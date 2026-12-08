%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(tr_numbers, [ tr_cardinal_words/2, tr_ordinal_words/2, tr_ordinal_of/2, tr_attach/3,
                        tr_digit_word/2, tr_unit_word/2, tr_tens_word/2, tr_scale_word/2,
                        tr_digits_reading/2, tr_number_word/1, tr_cardinal//1, tr_ordinal//1,
                        tr_cardinal_suffixed//2, tr_ordinal_suffixed//2, tr_split_number_word/3,
                        tr_digits_value/2, tr_decimal_words/3, tr_roman/2, tr_group_digits/2,
                        tr_valid_suffix/2, tr_soft_stem/2 ]).
:- use_module(tr_chars).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  Turkish numbers.

    Cardinals are written as separate words: "iki yüz elli üç", "bin",
    "bin dokuz yüz doksan", "bir milyon". No "bir" before "yüz" or "bin".
    Ordinals add -(I)ncI to the last word: "yirmi birinci", "dördüncü".
    Words are char lists; a number reads as a list of words.
*/

tr_digit_word(0, "sıfır").
tr_digit_word(N, W) :- tr_unit_word(N, W).

tr_unit_word(1, "bir"). tr_unit_word(2, "iki"). tr_unit_word(3, "üç").
tr_unit_word(4, "dört"). tr_unit_word(5, "beş"). tr_unit_word(6, "altı").
tr_unit_word(7, "yedi"). tr_unit_word(8, "sekiz"). tr_unit_word(9, "dokuz").

tr_tens_word(1, "on"). tr_tens_word(2, "yirmi"). tr_tens_word(3, "otuz").
tr_tens_word(4, "kırk"). tr_tens_word(5, "elli"). tr_tens_word(6, "altmış").
tr_tens_word(7, "yetmiş"). tr_tens_word(8, "seksen"). tr_tens_word(9, "doksan").

tr_scale_word(1000000000000000, "katrilyon").
tr_scale_word(1000000000000, "trilyon").
tr_scale_word(1000000000, "milyar").
tr_scale_word(1000000, "milyon").

tr_number_word(W) :- ( nonvar(W) -> W = [F|_], tr_nw_first(F, W), ! ; tr_number_word_(W) ).
tr_number_word_(W) :- tr_digit_word(_, W).
tr_number_word_(W) :- tr_tens_word(_, W).
tr_number_word_(W) :- tr_scale_word(_, W).
tr_number_word_("yüz").
tr_number_word_("bin").

% ---------------------------------------------------------------------------
% Generation
% ---------------------------------------------------------------------------

tr_cardinal_words(0, ["sıfır"]) :- !.
tr_cardinal_words(N, Ws) :- N > 0, tr_card_scales(N, Ws).

tr_card_scales(N, Ws) :-
    (   tr_scale_word(S, SW), N >= S
    ->  K is N // S, R is N mod S,
        tr_triple(K, KW), append(KW, [SW], W1),
        tr_card_scales(R, W2), append(W1, W2, Ws)
    ;   N >= 1000
    ->  K is N // 1000, R is N mod 1000,
        ( K =:= 1 -> W1 = ["bin"] ; tr_triple(K, KW), append(KW, ["bin"], W1) ),
        tr_triple(R, W2), append(W1, W2, Ws)
    ;   tr_triple(N, Ws)
    ).

%  0..999; 0 gives no words.
tr_triple(N, Ws) :-
    H is N // 100, T is (N mod 100) // 10, U is N mod 10,
    (   H =:= 0 -> HW = [] ; H =:= 1 -> HW = ["yüz"] ; tr_unit_word(H, HU), HW = [HU, "yüz"] ),
    ( T =:= 0 -> TW = [] ; tr_tens_word(T, TT), TW = [TT] ),
    ( U =:= 0 -> UW = [] ; tr_unit_word(U, UU), UW = [UU] ),
    append([HW, TW, UW], Ws).

tr_ordinal_words(N, Ws) :-
    tr_cardinal_words(N, Cs), append(Init, [Last], Cs), tr_ordinal_of(Last, O), append(Init, [O], Ws).

%  "bir" -> "birinci", "dört" -> "dördüncü", "altı" -> "altıncı".
tr_ordinal_of(W, O) :- nonvar(W), tr_ord_word(W, O0), !, O = O0.
tr_ordinal_of(W, O) :- nonvar(W),
    tr_soft_stem(W, S), tr_harmonize(S, [o('I'), n, c, 'I'], Suf), append(S, Suf, O).

tr_ord_word("sıfır", "sıfırıncı"). tr_ord_word("bir", "birinci"). tr_ord_word("iki", "ikinci").
tr_ord_word("üç", "üçüncü"). tr_ord_word("dört", "dördüncü"). tr_ord_word("beş", "beşinci").
tr_ord_word("altı", "altıncı"). tr_ord_word("yedi", "yedinci"). tr_ord_word("sekiz", "sekizinci").
tr_ord_word("dokuz", "dokuzuncu"). tr_ord_word("on", "onuncu"). tr_ord_word("yirmi", "yirminci").
tr_ord_word("otuz", "otuzuncu"). tr_ord_word("kırk", "kırkıncı"). tr_ord_word("elli", "ellinci").
tr_ord_word("altmış", "altmışıncı"). tr_ord_word("yetmiş", "yetmişinci"). tr_ord_word("seksen", "sekseninci").
tr_ord_word("doksan", "doksanıncı"). tr_ord_word("yüz", "yüzüncü"). tr_ord_word("bin", "bininci").
tr_ord_word("milyon", "milyonuncu"). tr_ord_word("milyar", "milyarıncı"). tr_ord_word("trilyon", "trilyonuncu").
tr_ord_word("katrilyon", "katrilyonuncu").

%  The stem before a vowel suffix: only "dört" softens among number words.
tr_soft_stem("dört", "dörd") :- !.
tr_soft_stem(W, W).

%  tr_attach(+Words, +Suffix, -Words2): a written suffix on the last word,
%  "beş"+"te" -> "beşte", "dört"+"e" -> "dörde".
tr_attach(Ws, [], Ws) :- !.
tr_attach(Ws, Suf, Ws2) :-
    append(Init, [Last], Ws),
    (   Suf = [V|_], tr_vowel(V) -> tr_soft_stem(Last, Stem) ; Stem = Last ),
    append(Stem, Suf, L2), append(Init, [L2], Ws2).

%  Digits as read after a decimal comma or in a group: leading zeros one by
%  one ("05" -> "sıfır beş"), the rest as one number.
tr_digits_reading(Ds, Ws) :-
    (   Ds = ['0'|Rest], Rest \== [] -> tr_digits_reading(Rest, W1), Ws = ["sıfır"|W1]
    ;   tr_digits_value(Ds, N), tr_cardinal_words(N, Ws)
    ).

tr_digits_value(Ds, N) :- number_chars(N, Ds).

%  "3,25" -> ["üç", "virgül", "yirmi", "beş"]
%  Longer fractions digit by digit: "3,14159" -> "üç virgül bir dört bir beş dokuz".
tr_decimal_words(IntDs, FracDs, Ws) :-
    tr_digits_value(IntDs, I), tr_cardinal_words(I, IW),
    (   length(FracDs, L), L > 3 -> tr_digit_words(FracDs, FW)
    ;   tr_digits_reading(FracDs, FW)
    ),
    append(IW, ["virgül"|FW], Ws).
tr_digit_words([], []).
tr_digit_words([D|Ds], [W|Ws]) :- number_chars(N, [D]), tr_digit_word(N, W), tr_digit_words(Ds, Ws).

%  Thousands with dots: "1250000" -> "1.250.000".
tr_group_digits(Ds, Out) :-
    reverse(Ds, R), tr_group3(R, G), reverse(G, Out).
tr_group3([A, B, C, D|Rest], [A, B, C, ('.')|Out]) :- !, tr_group3([D|Rest], Out).
tr_group3(Ds, Ds).

% ---------------------------------------------------------------------------
% Parsing (word lists): tr_cardinal(-N)//, tr_ordinal(-N)//
% ---------------------------------------------------------------------------

tr_cardinal(0) --> ["sıfır"].
tr_cardinal(N) --> tr_scaled(N, 1000000000000000000), { N > 0 }.

%  Parts in decreasing order: each scale at most once.
tr_scaled(N, Max) --> tr_scale_part(V, S, Max), tr_scaled_rest(R, S), { N is V + R }.
tr_scaled_rest(R, S) --> tr_scaled(R, S), !.
tr_scaled_rest(0, _) --> [].

tr_scale_part(V, S, Max) -->
    tr_triple_p(K), [SW], { tr_scale_word(S, SW), S < Max, V is K * S }.
tr_scale_part(1000, 1000, Max) --> { 1000 < Max }, ["bin"].
tr_scale_part(V, 1000, Max) --> { 1000 < Max }, tr_triple_p(K), { K >= 2 }, ["bin"], { V is K * 1000 }.
tr_scale_part(V, 1, Max) --> { 1 < Max }, tr_triple_p(V).

%  1..999 (as words)
tr_triple_p(N) --> tr_hundreds(H), tr_tens_p(T), tr_units_p(U), { N is H + T + U, N > 0 }.
tr_hundreds(H) --> [W], { tr_unit_word(D, W), D >= 2 }, ["yüz"], !, { H is D * 100 }.
tr_hundreds(100) --> ["yüz"], !.
tr_hundreds(0) --> [].
tr_tens_p(T) --> [W], { tr_tens_word(D, W) }, !, { T is D * 10 }.
tr_tens_p(0) --> [].
tr_units_p(U) --> [W], { tr_unit_word(U, W) }, !.
tr_units_p(0) --> [].

%  A cardinal whose last word carries a suffix: "iki bin yirmi dörtte"
%  -> 2024, "te". The suffix may be empty.
tr_cardinal_suffixed(N, Suf, Ws, Rest) :-
    Ws = [_|_],
    tr_prefix_split(Ws, Pre, Last, Rest),
    tr_split_number_word(Last, Base, Suf), Suf \== [],
    append(Pre, [Base], NWs), phrase(tr_cardinal(N), NWs).

%  Splits "dörde" into "dört" + "e", "beşte" into "beş" + "te".
tr_split_number_word(W, Base, Suf) :-
    W = [F|_], tr_nw_first(F, Base),
    (   append(Base, Suf, W)
    ;   Base == "dört", append("dörd", Suf, W), Suf = [V|_], tr_vowel(V)
    ),
    Suf \== [],
    \+ ( tr_ordinal_of(Base, O), append(O, _, W) ),
    tr_valid_suffix(Base, Suf).

%  Number words by first letter.
tr_nw_first('s', "sıfır"). tr_nw_first('s', "sekiz"). tr_nw_first('s', "seksen").
tr_nw_first('b', "bir"). tr_nw_first('b', "beş"). tr_nw_first('b', "bin").
tr_nw_first('i', "iki"). tr_nw_first('ü', "üç"). tr_nw_first('d', "dört"). tr_nw_first('d', "dokuz").
tr_nw_first('d', "doksan"). tr_nw_first('a', "altı"). tr_nw_first('a', "altmış").
tr_nw_first('y', "yedi"). tr_nw_first('y', "yirmi"). tr_nw_first('y', "yetmiş"). tr_nw_first('y', "yüz").
tr_nw_first('o', "on"). tr_nw_first('o', "otuz"). tr_nw_first('k', "kırk"). tr_nw_first('k', "katrilyon").
tr_nw_first('e', "elli"). tr_nw_first('m', "milyon"). tr_nw_first('m', "milyar"). tr_nw_first('t', "trilyon").

%  Words of a list: a prefix and the word after it.
tr_prefix_split([W|Ws], [], W, Ws).
tr_prefix_split([W|Ws], [W|Pre], Last, Rest) :- tr_prefix_split(Ws, Pre, Last, Rest).

%  Suffixes after a number: up to four endings (case, plural, possessive,
%  -lIk, -lI, -DAki ...), each in harmony with what precedes it.
tr_valid_suffix(Base, Suf) :- tr_suf_parse(Base, Suf, 0), !.
tr_suf_parse(_, [], N) :- N > 0.
tr_suf_parse(Stem, Suf, N) :-
    N < 4, Suf = [C|_], tr_suffix_mf(C, T), tr_harmonize(Stem, T, M), M \== [],
    append(M, Rest, Suf), append(Stem, M, Stem2), N1 is N + 1,
    tr_suf_parse(Stem2, Rest, N1).

%  tr_suffix_mf(FirstChar, Template): the templates below by the letters
%  they can start with (generated from them).
tr_suffix_mf('i', [b(y), 'I']).
tr_suffix_mf('u', [b(y), 'I']).
tr_suffix_mf('y', [b(y), 'I']).
tr_suffix_mf('ü', [b(y), 'I']).
tr_suffix_mf('ı', [b(y), 'I']).
tr_suffix_mf('a', [b(y), 'A']).
tr_suffix_mf('e', [b(y), 'A']).
tr_suffix_mf('y', [b(y), 'A']).
tr_suffix_mf('d', ['D', 'A']).
tr_suffix_mf('t', ['D', 'A']).
tr_suffix_mf('d', ['D', 'A', n]).
tr_suffix_mf('t', ['D', 'A', n]).
tr_suffix_mf('i', [b(n), 'I', n]).
tr_suffix_mf('n', [b(n), 'I', n]).
tr_suffix_mf('u', [b(n), 'I', n]).
tr_suffix_mf('ü', [b(n), 'I', n]).
tr_suffix_mf('ı', [b(n), 'I', n]).
tr_suffix_mf('l', [b(y), l, 'A']).
tr_suffix_mf('y', [b(y), l, 'A']).
tr_suffix_mf('l', [l, 'A', r]).
tr_suffix_mf('i', [b(s), 'I']).
tr_suffix_mf('s', [b(s), 'I']).
tr_suffix_mf('u', [b(s), 'I']).
tr_suffix_mf('ü', [b(s), 'I']).
tr_suffix_mf('ı', [b(s), 'I']).
tr_suffix_mf('i', [o('I'), m]).
tr_suffix_mf('m', [o('I'), m]).
tr_suffix_mf('u', [o('I'), m]).
tr_suffix_mf('ü', [o('I'), m]).
tr_suffix_mf('ı', [o('I'), m]).
tr_suffix_mf('i', [o('I'), n]).
tr_suffix_mf('n', [o('I'), n]).
tr_suffix_mf('u', [o('I'), n]).
tr_suffix_mf('ü', [o('I'), n]).
tr_suffix_mf('ı', [o('I'), n]).
tr_suffix_mf('i', [o('I'), m, 'I', z]).
tr_suffix_mf('m', [o('I'), m, 'I', z]).
tr_suffix_mf('u', [o('I'), m, 'I', z]).
tr_suffix_mf('ü', [o('I'), m, 'I', z]).
tr_suffix_mf('ı', [o('I'), m, 'I', z]).
tr_suffix_mf('i', [o('I'), n, 'I', z]).
tr_suffix_mf('n', [o('I'), n, 'I', z]).
tr_suffix_mf('u', [o('I'), n, 'I', z]).
tr_suffix_mf('ü', [o('I'), n, 'I', z]).
tr_suffix_mf('ı', [o('I'), n, 'I', z]).
tr_suffix_mf('l', [l, 'I', k]).
tr_suffix_mf('l', [l, 'I', 'ğ']).
tr_suffix_mf('l', [l, 'I']).
tr_suffix_mf('s', [s, 'I', z]).
tr_suffix_mf('d', ['D', 'I', r]).
tr_suffix_mf('t', ['D', 'I', r]).
tr_suffix_mf('d', [b(y), 'D', 'I']).
tr_suffix_mf('t', [b(y), 'D', 'I']).
tr_suffix_mf('y', [b(y), 'D', 'I']).
tr_suffix_mf('s', [b(y), s, 'A']).
tr_suffix_mf('y', [b(y), s, 'A']).
tr_suffix_mf('c', ['C', 'I']).
tr_suffix_mf('ç', ['C', 'I']).
tr_suffix_mf('k', [k, i]).
tr_suffix_mf('a', [b('ş'), 'A', r]).
tr_suffix_mf('e', [b('ş'), 'A', r]).
tr_suffix_mf('ş', [b('ş'), 'A', r]).
tr_suffix_mf('n', [n, 'A']).
tr_suffix_mf('n', [n, 'I']).
tr_suffix_mf('n', [n, 'D', 'A']).
tr_suffix_mf('n', [n, 'D', 'A', n]).
tr_suffix_mf('c', [c, 'A']).
tr_suffix_mf('d', ['D', 'A', k, i]).
tr_suffix_mf('t', ['D', 'A', k, i]).

tr_suffix_m([b(y), 'I']).            % -(y)I
tr_suffix_m([b(y), 'A']).            % -(y)A
tr_suffix_m(['D', 'A']).             % -DA
tr_suffix_m(['D', 'A', n]).          % -DAn
tr_suffix_m([b(n), 'I', n]).         % -(n)In
tr_suffix_m([b(y), l, 'A']).         % -(y)lA
tr_suffix_m([l, 'A', r]).            % -lAr
tr_suffix_m([b(s), 'I']).            % -(s)I
tr_suffix_m([o('I'), m]).            % -(I)m
tr_suffix_m([o('I'), n]).            % -(I)n
tr_suffix_m([o('I'), m, 'I', z]).    % -(I)mIz
tr_suffix_m([o('I'), n, 'I', z]).    % -(I)nIz
tr_suffix_m([l, 'I', k]).            % -lIk
tr_suffix_m([l, 'I', 'ğ']).          % -lIğ
tr_suffix_m([l, 'I']).               % -lI
tr_suffix_m([s, 'I', z]).            % -sIz
tr_suffix_m(['D', 'I', r]).          % -DIr
tr_suffix_m([b(y), 'D', 'I']).       % -(y)DI
tr_suffix_m([b(y), s, 'A']).         % -(y)sA
tr_suffix_m(['C', 'I']).             % -CI
tr_suffix_m([k, i]).                 % -ki
tr_suffix_m([b('ş'), 'A', r]).       % -(ş)Ar distributive
tr_suffix_m([n, 'A']).               % -nA (after a possessive)
tr_suffix_m([n, 'I']).               % -nI
tr_suffix_m([n, 'D', 'A']).          % -nDA
tr_suffix_m([n, 'D', 'A', n]).       % -nDAn
tr_suffix_m([c, 'A']).               % -cA ("yüzlerce")
tr_suffix_m(['D', 'A', k, i]).       % -DAki

%  Ordinals: "yirmi birinci" -> 21; with a suffix: "birincisi" -> 1, "si".
tr_ordinal(N) --> tr_ordinal_suffixed(N, []).
tr_ordinal_suffixed(N, Suf, Ws, Rest) :-
    tr_prefix_split(Ws, Pre, Last, Rest),
    tr_ordinal_split(Last, Base, Suf),
    append(Pre, [Base], NWs), phrase(tr_cardinal(N), NWs).
tr_ordinal_split(W, Base, Suf) :-
    W = [F|_], tr_nw_first(F, Base), tr_ord_word(Base, O), append(O, Suf, W),
    ( Suf == [] -> true ; tr_valid_suffix(O, Suf) ).

% ---------------------------------------------------------------------------
% Roman numerals
% ---------------------------------------------------------------------------

tr_roman(Cs, N) :-
    Cs = [_|_], tr_roman_vals(Cs, Vs), tr_roman_sum(Vs, N), N > 0, N < 4000,
    tr_roman_write(N, W), W == Cs.
tr_roman_vals([], []).
tr_roman_vals([C|Cs], [V|Vs]) :- tr_roman_val(C, V), tr_roman_vals(Cs, Vs).
tr_roman_val('I', 1). tr_roman_val('V', 5). tr_roman_val('X', 10). tr_roman_val('L', 50).
tr_roman_val('C', 100). tr_roman_val('D', 500). tr_roman_val('M', 1000).
tr_roman_sum([], 0).
tr_roman_sum([V], V) :- !.
tr_roman_sum([V, W|Vs], N) :- tr_roman_sum([W|Vs], N0), ( V < W -> N is N0 - V ; N is N0 + V ).
tr_roman_write(0, []) :- !.
tr_roman_write(N, Cs) :-
    member(V-S, [1000-"M", 900-"CM", 500-"D", 400-"CD", 100-"C", 90-"XC", 50-"L", 40-"XL",
                 10-"X", 9-"IX", 5-"V", 4-"IV", 1-"I"]),
    N >= V, !, N1 is N - V, tr_roman_write(N1, Rest), append(S, Rest, Cs).
