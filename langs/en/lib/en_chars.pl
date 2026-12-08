%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(en_chars, [ en_lower_char/2, en_upper_char/2, en_lower/2, en_cap/2, en_letter/1,
                      en_upper_letter/1, en_lower_letter/1, en_digit/1, en_space/1, en_apostrophe/1,
                      en_all_upper/1, en_join/3, en_split_spaces/2, en_clean_input/2, en_all_digits/1,
                      en_vowel/1 ]).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  English characters. */

en_lower_char(C, L) :- en_case(L, C), !.
en_lower_char(C, C).
en_upper_char(C, U) :- en_case(C, U), !.
en_upper_char(C, C).
en_case(a, 'A'). en_case(b, 'B'). en_case(c, 'C'). en_case(d, 'D'). en_case(e, 'E'). en_case(f, 'F').
en_case(g, 'G'). en_case(h, 'H'). en_case(i, 'I'). en_case(j, 'J'). en_case(k, 'K'). en_case(l, 'L').
en_case(m, 'M'). en_case(n, 'N'). en_case(o, 'O'). en_case(p, 'P'). en_case(q, 'Q'). en_case(r, 'R').
en_case(s, 'S'). en_case(t, 'T'). en_case(u, 'U'). en_case(v, 'V'). en_case(w, 'W'). en_case(x, 'X').
en_case(y, 'Y'). en_case(z, 'Z').
en_case('é', 'É'). en_case('è', 'È'). en_case('à', 'À'). en_case('ü', 'Ü'). en_case('ö', 'Ö').
en_case('ä', 'Ä'). en_case('ñ', 'Ñ'). en_case('ç', 'Ç'). en_case('á', 'Á'). en_case('í', 'Í').
en_case('ó', 'Ó'). en_case('ú', 'Ú'). en_case('ê', 'Ê'). en_case('ï', 'Ï').

en_lower([], []).
en_lower([C|Cs], [L|Ls]) :- en_lower_char(C, L), en_lower(Cs, Ls).
en_cap([], []).
en_cap([C|Cs], [U|Cs]) :- en_upper_char(C, U).
en_letter(C) :- en_case(C, _), !.
en_letter(C) :- en_case(_, C).
en_lower_letter(C) :- en_case(C, _).
en_upper_letter(C) :- en_case(_, C).
en_digit(C) :- memberchk(C, "0123456789").
en_all_digits([D]) :- en_digit(D).
en_all_digits([D|Ds]) :- en_digit(D), en_all_digits(Ds).
en_vowel(C) :- memberchk(C, "aeiouAEIOU").
en_space(C) :- memberchk(C, " \t\n\r\x00A0\\x202F\\x2009\").
en_apostrophe(C) :- memberchk(C, "'’").
en_all_upper([C|Cs]) :- en_upper_letter(C), en_all_upper_(Cs).
en_all_upper_([]).
en_all_upper_([C|Cs]) :- en_upper_letter(C), en_all_upper_(Cs).

en_join(_, [], []).
en_join(_, [W], W) :- !.
en_join(Sep, [W|Ws], Out) :- en_join(Sep, Ws, Rest), append(W, Sep, W1), append(W1, Rest, Out).
en_split_spaces(Cs, Ws) :- skip_sp(Cs, Cs1), split_(Cs1, Ws).
split_([], []) :- !.
split_(Cs, [W|Ws]) :- word_(Cs, W, Rest), skip_sp(Rest, Rest1), split_(Rest1, Ws).
word_([], [], []).
word_([C|Cs], W, Rest) :- ( en_space(C) -> W = [], Rest = [C|Cs] ; W = [C|W1], word_(Cs, W1, Rest) ).
skip_sp([C|Cs], R) :- en_space(C), !, skip_sp(Cs, R).
skip_sp(Cs, Cs).

%  Curly quotes and apostrophes as straight ones; Cyrillic look-alikes in Latin words.
en_clean_input([], []).
en_clean_input([C|Cs], [O|Os]) :-
    (   C == '’' -> O = '\''
    ;   C == '‘' -> O = '\''
    ;   homoglyph(C, L) -> O = L
    ;   O = C
    ),
    en_clean_input(Cs, Os).
homoglyph('а', a). homoglyph('е', e). homoglyph('о', o). homoglyph('р', p). homoglyph('с', c).
homoglyph('х', x). homoglyph('у', y). homoglyph('А', 'A'). homoglyph('Е', 'E'). homoglyph('О', 'O').
homoglyph('Р', 'P'). homoglyph('С', 'C'). homoglyph('Т', 'T'). homoglyph('Н', 'H'). homoglyph('К', 'K').
homoglyph('М', 'M'). homoglyph('В', 'B'). homoglyph('Х', 'X').
