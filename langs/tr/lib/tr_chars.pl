%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(tr_chars, [ tr_lower_char/2, tr_upper_char/2, tr_lower/2, tr_cap/2, tr_letter/1,
                      tr_upper_letter/1, tr_lower_letter/1, tr_digit/1, tr_vowel/1,
                      tr_last_vowel/2, tr_voiceless/1, tr_ends_vowel/1, tr_harmonize/3,
                      tr_reharmonize/3, tr_join/3, tr_split_spaces/2, tr_apostrophe/1,
                      tr_all_upper/1, tr_clean_input/2, tr_space/1, tr_template/2 ]).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  Turkish characters: case mapping (I/ı, İ/i), letters, vowel harmony and
    suffix joining.

    tr_harmonize(+Stem, +Template, -Suffix): renders a suffix template on a
    stem. Template letters: 'A' (a/e), 'I' (ı/i/u/ü), 'D' (d/t), 'C' (c/ç),
    'G' (g/k... unused), y/n/s in parentheses as buffers: [b(y)|...] keeps
    the buffer only after a vowel; [o('I')|...] an optional vowel dropped
    after a vowel. Everything else is copied.
*/

tr_lower_char(C, L) :- tr_case(L, C), !.
tr_lower_char(C, C).
tr_upper_char(C, U) :- tr_case(C, U), !.
tr_upper_char(C, C).

tr_case(a, 'A'). tr_case(b, 'B'). tr_case(c, 'C'). tr_case('ç', 'Ç'). tr_case(d, 'D').
tr_case(e, 'E'). tr_case(f, 'F'). tr_case(g, 'G'). tr_case('ğ', 'Ğ'). tr_case(h, 'H').
tr_case('ı', 'I'). tr_case(i, 'İ'). tr_case(j, 'J'). tr_case(k, 'K'). tr_case(l, 'L').
tr_case(m, 'M'). tr_case(n, 'N'). tr_case(o, 'O'). tr_case('ö', 'Ö'). tr_case(p, 'P').
tr_case(r, 'R'). tr_case(s, 'S'). tr_case('ş', 'Ş'). tr_case(t, 'T'). tr_case(u, 'U').
tr_case('ü', 'Ü'). tr_case(v, 'V'). tr_case(y, 'Y'). tr_case(z, 'Z').
tr_case(q, 'Q'). tr_case(w, 'W'). tr_case(x, 'X').
tr_case('â', 'Â'). tr_case('î', 'Î'). tr_case('û', 'Û').

tr_lower([], []).
tr_lower([C|Cs], [L|Ls]) :- tr_lower_char(C, L), tr_lower(Cs, Ls).

tr_cap([], []).
tr_cap([C|Cs], [U|Cs]) :- tr_upper_char(C, U).

tr_letter(C) :- tr_lower_letter(C), !.
tr_letter(C) :- tr_upper_letter(C).
tr_lower_letter(C) :- tr_case(C, _), !.
tr_lower_letter(C) :- memberchk(C, "äëïöüéèàáóòúùñßœæ").
tr_upper_letter(C) :- tr_case(_, C), !.
tr_upper_letter(C) :- memberchk(C, "ÄËÏÉÈÀÁÓÒÚÙÑ").
tr_digit(C) :- memberchk(C, "0123456789").
tr_space(C) :- memberchk(C, " \t\n\r\x00A0\\x202F\\x2009\").
tr_apostrophe(C) :- memberchk(C, "'’ʼ`′").

tr_all_upper([C|Cs]) :- tr_upper_letter(C), tr_all_upper_(Cs).
tr_all_upper_([]).
tr_all_upper_([C|Cs]) :- tr_upper_letter(C), tr_all_upper_(Cs).

tr_vowel(C) :- memberchk(C, "aeıioöuüâîûAEIİOÖUÜ").

%  The last vowel of a word, lowercased; words without one ("km") count as e.
tr_last_vowel(W, V) :- reverse(W, R), tr_first_vowel(R, V0), !, tr_lower_char(V0, V1), tr_plain_vowel(V1, V).
tr_last_vowel(_, e).
tr_first_vowel([C|_], C) :- tr_vowel(C), !.
tr_first_vowel([_|Cs], V) :- tr_first_vowel(Cs, V).
tr_plain_vowel('â', a) :- !.
tr_plain_vowel('î', i) :- !.
tr_plain_vowel('û', u) :- !.
tr_plain_vowel(V, V).

tr_voiceless(C) :- tr_lower_char(C, L), memberchk(L, "fstkçşhp").
tr_ends_vowel(W) :- last(W, C), tr_vowel(C).

%  Two-way (A) and four-way (I) harmony after a vowel.
tr_harm_a(V, a) :- memberchk(V, "aıou"), !.
tr_harm_a(_, e).
tr_harm_i(V, 'ı') :- memberchk(V, "aı"), !.
tr_harm_i(V, u) :- memberchk(V, "ou"), !.
tr_harm_i(V, 'ü') :- memberchk(V, "öü"), !.
tr_harm_i(_, i).

tr_harmonize(Stem, Template, Suffix) :-
    tr_last_vowel(Stem, V),
    ( Stem == [] -> Last = a ; last(Stem, Last) ),
    tr_render(Template, V, Last, Suffix).

%  tr_render(+Template, +PrevVowel, +PrevChar, -Out): buffers b(C) and
%  optional vowels o(T) depend on the sound before them.
tr_render([], _, _, []).
tr_render([b(B)|Ts], V, P, Out) :- !,
    ( tr_vowel(P) -> Out = [B|Out1], P1 = B ; Out = Out1, P1 = P ),
    tr_render(Ts, V, P1, Out1).
tr_render([o(T)|Ts], V, P, Out) :- !,
    ( tr_vowel(P) -> tr_render(Ts, V, P, Out) ; tr_render([T|Ts], V, P, Out) ).
tr_render([T|Ts], V, P, [C|Out]) :-
    (   T == 'A' -> tr_harm_a(V, C), V1 = C
    ;   T == 'I' -> tr_harm_i(V, C), V1 = C
    ;   T == 'D' -> ( tr_voiceless(P) -> C = t ; C = d ), V1 = V
    ;   T == 'C' -> ( tr_voiceless(P) -> C = 'ç' ; C = c ), V1 = V
    ;   C = T, ( tr_vowel(C) -> tr_lower_char(C, V2), tr_plain_vowel(V2, V1) ; V1 = V )
    ),
    tr_render(Ts, V1, C, Out).

%  tr_reharmonize(+NewStem, +WrittenSuffix, -Suffix): a suffix written after a
%  symbol or digits ("TL'ye", "km'de") moved onto the spoken stem ("lira",
%  "kilometre"): vowels follow the new stem, d/t and c/ç its last sound,
%  and the y/n/s buffer is kept only after a vowel.
tr_reharmonize(Stem, Suf0, Suf) :-
    tr_lower(Suf0, Suf1), tr_template(Suf1, T0),
    (   tr_ends_vowel(Stem), T0 = [First|_], tr_vowel_t(First)
    ->  ( T0 = ['I', n|_] -> T = [b(n)|T0] ; T = [b(y)|T0] )
    ;   T = T0
    ),
    tr_harmonize(Stem, T, Suf).
tr_vowel_t(T) :- memberchk(T, ['A', 'I']), !.
tr_vowel_t(T) :- tr_vowel(T).

%  A written suffix as a template.
tr_template(Cs, T) :-
    (   Cs = [B, V|Rest], memberchk(B, "yns"), tr_vowel(V)
    ->  T = [b(B)|T1], tr_template_(true, [V|Rest], T1)
    ;   tr_template_(true, Cs, T)
    ).
tr_template_(_, [], []).
tr_template_(Start, [C|Cs], [T|Ts]) :-
    (   memberchk(C, "ae") -> T = 'A'
    ;   memberchk(C, "ıiuü") -> T = 'I'
    ;   memberchk(C, "dt"), Start == true -> T = 'D'
    ;   memberchk(C, "dt"), Cs = [N|_], memberchk(N, "aeıiuü") -> T = 'D'
    ;   memberchk(C, "cç") -> T = 'C'
    ;   T = C
    ),
    tr_template_(false, Cs, Ts).

%  Words joined with a separator, and split on spaces.
tr_join(_, [], []).
tr_join(_, [W], W) :- !.
tr_join(Sep, [W|Ws], Out) :- tr_join(Sep, Ws, Rest), append(W, Sep, W1), append(W1, Rest, Out).

tr_split_spaces(Cs, Ws) :- tr_skip_sp(Cs, Cs1), tr_split_(Cs1, Ws).
tr_split_([], []) :- !.
tr_split_(Cs, [W|Ws]) :- tr_word_(Cs, W, Rest), tr_skip_sp(Rest, Rest1), tr_split_(Rest1, Ws).
tr_word_([], [], []).
tr_word_([C|Cs], W, Rest) :-
    ( tr_space(C) -> W = [], Rest = [C|Cs] ; W = [C|W1], tr_word_(Cs, W1, Rest) ).
tr_skip_sp([C|Cs], R) :- tr_space(C), !, tr_skip_sp(Cs, R).
tr_skip_sp(Cs, Cs).

%  Input clean-up: "i" + combining dot above (a naive lowercase of "İ") -> "i".
%  Cyrillic look-alikes inside Latin words ("Аnkara" with a Cyrillic А) -> Latin.
tr_clean_input(Cs0, Out) :- tr_clean_dot(Cs0, Cs1), tr_homoglyphs(Cs1, none, Out).
tr_clean_dot([], []).
tr_clean_dot([C, '\x307\'|Cs], [C|Os]) :- !, tr_clean_dot(Cs, Os).
tr_clean_dot([C|Cs], [C|Os]) :- tr_clean_dot(Cs, Os).

tr_homoglyphs([], _, []).
tr_homoglyphs([C|Cs], Prev, [O|Os]) :-
    (   tr_homoglyph(C, L), ( tr_latin_letter(Prev) ; Cs = [N|_], tr_latin_letter(N) ) -> O = L
    ;   O = C
    ),
    tr_homoglyphs(Cs, O, Os).
tr_latin_letter(C) :- C \== none, tr_letter(C), \+ tr_homoglyph(C, _).
tr_homoglyph('а', a). tr_homoglyph('е', e). tr_homoglyph('о', o). tr_homoglyph('р', p).
tr_homoglyph('с', c). tr_homoglyph('у', y). tr_homoglyph('х', x). tr_homoglyph('і', i).
tr_homoglyph('ј', j). tr_homoglyph('А', 'A'). tr_homoglyph('В', 'B'). tr_homoglyph('Е', 'E').
tr_homoglyph('К', 'K'). tr_homoglyph('М', 'M'). tr_homoglyph('Н', 'H'). tr_homoglyph('О', 'O').
tr_homoglyph('Р', 'P'). tr_homoglyph('С', 'C'). tr_homoglyph('Т', 'T'). tr_homoglyph('Х', 'X').
