%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(pl_chars, [ pl_lower_char/2, pl_upper_char/2, pl_lower/2, pl_cap/2, pl_letter/1,
                      pl_upper_letter/1, pl_lower_letter/1, pl_digit/1, pl_space/1, pl_apostrophe/1,
                      pl_all_upper/1, pl_join/3, pl_split_spaces/2, pl_clean_input/2, pl_fold/2,
                      pl_all_digits/1 ]).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  Polish characters: case, letters, input clean-up. */

pl_lower_char(C, L) :- pl_case(L, C), !.
pl_lower_char(C, C).
pl_upper_char(C, U) :- pl_case(C, U), !.
pl_upper_char(C, C).

pl_case(a, 'A'). pl_case(b, 'B'). pl_case(c, 'C'). pl_case(d, 'D'). pl_case(e, 'E').
pl_case(f, 'F'). pl_case(g, 'G'). pl_case(h, 'H'). pl_case(i, 'I'). pl_case(j, 'J').
pl_case(k, 'K'). pl_case(l, 'L'). pl_case(m, 'M'). pl_case(n, 'N'). pl_case(o, 'O').
pl_case(p, 'P'). pl_case(q, 'Q'). pl_case(r, 'R'). pl_case(s, 'S'). pl_case(t, 'T').
pl_case(u, 'U'). pl_case(v, 'V'). pl_case(w, 'W'). pl_case(x, 'X'). pl_case(y, 'Y').
pl_case(z, 'Z').
pl_case('ą', 'Ą'). pl_case('ć', 'Ć'). pl_case('ę', 'Ę'). pl_case('ł', 'Ł'). pl_case('ń', 'Ń').
pl_case('ó', 'Ó'). pl_case('ś', 'Ś'). pl_case('ź', 'Ź'). pl_case('ż', 'Ż').

pl_lower([], []).
pl_lower([C|Cs], [L|Ls]) :- pl_lower_char(C, L), pl_lower(Cs, Ls).
pl_cap([], []).
pl_cap([C|Cs], [U|Cs]) :- pl_upper_char(C, U).

pl_letter(C) :- pl_case(C, _), !.
pl_letter(C) :- pl_case(_, C), !.
pl_letter(C) :- memberchk(C, "éèàáúíñçäöüßÉÄÖÜčřšžěůý").
pl_lower_letter(C) :- pl_case(C, _), !.
pl_upper_letter(C) :- pl_case(_, C).
pl_digit(C) :- memberchk(C, "0123456789").
pl_all_digits([D]) :- pl_digit(D).
pl_all_digits([D|Ds]) :- pl_digit(D), pl_all_digits(Ds).
pl_space(C) :- memberchk(C, " \t\n\r\x00A0\\x202F\\x2009\").
pl_apostrophe(C) :- memberchk(C, "'’").

pl_all_upper([C|Cs]) :- pl_upper_letter(C), pl_all_upper_(Cs).
pl_all_upper_([]).
pl_all_upper_([C|Cs]) :- pl_upper_letter(C), pl_all_upper_(Cs).

%  The key words are compared by: lowercase.
pl_fold(Cs, Fs) :- pl_lower(Cs, Fs).

pl_join(_, [], []).
pl_join(_, [W], W) :- !.
pl_join(Sep, [W|Ws], Out) :- pl_join(Sep, Ws, Rest), append(W, Sep, W1), append(W1, Rest, Out).

pl_split_spaces(Cs, Ws) :- pl_skip_sp(Cs, Cs1), pl_split_(Cs1, Ws).
pl_split_([], []) :- !.
pl_split_(Cs, [W|Ws]) :- pl_word_(Cs, W, Rest), pl_skip_sp(Rest, Rest1), pl_split_(Rest1, Ws).
pl_word_([], [], []).
pl_word_([C|Cs], W, Rest) :- ( pl_space(C) -> W = [], Rest = [C|Cs] ; W = [C|W1], pl_word_(Cs, W1, Rest) ).
pl_skip_sp([C|Cs], R) :- pl_space(C), !, pl_skip_sp(Cs, R).
pl_skip_sp(Cs, Cs).

%  Decomposed letters (a + combining ogonek, z + combining dot, ...) -> one
%  character; typographic minus and non-breaking hyphen -> '-'.
pl_clean_input([], []).
pl_clean_input([C, M|Cs], [P|Os]) :- pl_compose(C, M, P), !, pl_clean_input(Cs, Os).
pl_clean_input(['\x2011\'|Cs], ['-'|Os]) :- !, pl_clean_input(Cs, Os).
pl_clean_input([C|Cs], [C|Os]) :- pl_clean_input(Cs, Os).
pl_compose(a, '\x328\', 'ą'). pl_compose(e, '\x328\', 'ę'). pl_compose('A', '\x328\', 'Ą'). pl_compose('E', '\x328\', 'Ę').
pl_compose(c, '\x301\', 'ć'). pl_compose(n, '\x301\', 'ń'). pl_compose(o, '\x301\', 'ó'). pl_compose(s, '\x301\', 'ś').
pl_compose(z, '\x301\', 'ź'). pl_compose(z, '\x307\', 'ż'). pl_compose('C', '\x301\', 'Ć'). pl_compose('N', '\x301\', 'Ń').
pl_compose('O', '\x301\', 'Ó'). pl_compose('S', '\x301\', 'Ś'). pl_compose('Z', '\x301\', 'Ź'). pl_compose('Z', '\x307\', 'Ż').
