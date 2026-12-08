%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(en_tokens, [ en_tokens/2, en_tokenize_subs/2, en_sentence_subs/2, en_byte_len/2 ]).
:- use_module(lib/en_chars).
:- use_module(lib/en_lexicon).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  Tokens for the rules (English): t(w, Letters), t(n, Digits), t(s, Spaces),
    t(p, [Char]) for anything else.

    Public tokenizer (en_tokenize_subs/2) and sentence splitter
    (en_sentence_subs/2): sub(ByteStart, ByteStop, Text) items.
*/

en_tokens([], []).
en_tokens([C|Cs], [t(T, [C|W])|Ts]) :-
    (   en_letter(C) -> T = w, en_run(en_letter, Cs, W, Rest)
    ;   en_digit(C) -> T = n, en_run(en_digit, Cs, W, Rest)
    ;   en_space(C) -> T = s, en_run(en_space, Cs, W, Rest)
    ;   T = p, W = [], Rest = Cs
    ),
    en_tokens(Rest, Ts).

en_run(P, [C|Cs], [C|W], Rest) :- call(P, C), !, en_run(P, Cs, W, Rest).
en_run(_, Cs, [], Cs).

% ---------------------------------------------------------------------------
% Public tokenizer: words (with an apostrophe suffix and inner hyphens),
% numbers (with inner . , : / between digits), and single other characters.
% ---------------------------------------------------------------------------

en_tokenize_subs(Cs, Subs) :- en_tok_items(Cs, 0, Subs).

en_tok_items([], _, []).
en_tok_items([C|Cs], B, Subs) :-
    (   en_space(C) -> en_byte_len([C], L), B1 is B + L, en_tok_items(Cs, B1, Subs)
    ;   en_tok_one([C|Cs], Tok, Rest), en_byte_len(Tok, L), B1 is B + L,
        Subs = [sub(B, B1, Tok)|Subs1], en_tok_items(Rest, B1, Subs1)
    ).

en_tok_one([C|Cs], [C|W], Rest) :-
    en_letter(C), !, en_word_body(Cs, W, Rest).
en_tok_one([C|Cs], [C|W], Rest) :-
    en_digit(C), !, en_num_body(Cs, W, Rest).
en_tok_one([C|Cs], [C], Cs).

en_word_body([C|Cs], [C|W], Rest) :- en_letter(C), !, en_word_body(Cs, W, Rest).
en_word_body([A, C|Cs], [A, C|W], Rest) :-
    ( en_apostrophe(A) ; A == ('-') ), en_letter(C), !, en_word_body(Cs, W, Rest).
en_word_body(Cs, [], Cs).

en_num_body([C|Cs], [C|W], Rest) :- en_digit(C), !, en_num_body(Cs, W, Rest).
en_num_body([S, C|Cs], [S, C|W], Rest) :-
    memberchk(S, ".,:/"), en_digit(C), !, en_num_body(Cs, W, Rest).
en_num_body([A, C|Cs], [A, C|W], Rest) :-
    en_apostrophe(A), en_letter(C), !, en_word_body(Cs, W, Rest).
en_num_body(Cs, [], Cs).

en_byte_len([], 0).
en_byte_len([C|Cs], N) :-
    char_code(C, K),
    ( K < 0x80 -> L = 1 ; K < 0x800 -> L = 2 ; K < 0x10000 -> L = 3 ; L = 4 ),
    en_byte_len(Cs, N0), N is N0 + L.

% ---------------------------------------------------------------------------
% Sentences: end at . ! ? … (and runs of them, closing quotes/brackets)
% followed by space and a capital letter, a digit, a quote or the end;
% not after a known abbreviation, a single capital initial, or an
% ordinal number ("5. sınıf" goes on in lowercase anyway).
% ---------------------------------------------------------------------------

en_sentence_subs(Cs, Subs) :- en_skip_spaces(Cs, Cs1, B), en_sent(Cs1, B, [], Subs).

%  en_sent(+Rest, +ByteStartOfCurrent, +CurrentReversed, -Subs)
en_sent([], B, Cur, Subs) :- en_flush(B, Cur, Subs, []).
en_sent([C|Cs], B, Cur, Subs) :-
    (   memberchk(C, ".!?…"), en_take_end(Cs, End, Rest), en_sentence_break(Cur, C, Rest)
    ->  append([C|End], [], E), reverse(E, ER), append(ER, Cur, Cur1),
        en_flush(B, Cur1, Subs, Subs1),
        reverse(Cur1, CurF), en_byte_len(CurF, L), B1 is B + L,
        en_skip_spaces(Rest, Rest1, SpB), B2 is B1 + SpB,
        en_sent(Rest1, B2, [], Subs1)
    ;   en_sent(Cs, B, [C|Cur], Subs)
    ).

en_take_end([C|Cs], [C|E], Rest) :- memberchk(C, ".!?…\"”»)’'"), !, en_take_end(Cs, E, Rest).
en_take_end(Cs, [], Cs).

en_skip_spaces([C|Cs], Rest, N) :- en_space(C), !, en_skip_spaces(Cs, Rest, N0), en_byte_len([C], L), N is N0 + L.
en_skip_spaces(Cs, Cs, 0).

en_sentence_break(CurRev, C, Rest) :-
    (   Rest = [] -> true
    ;   Rest = [S|R1], en_space(S), en_skip_spaces(R1, [N|_], _),
        ( en_upper_letter(N) ; en_digit(N) ; memberchk(N, "\"“«(-–—") )
    ),
    \+ ( C == ('.'), en_no_break_before(CurRev) ).

%  The word before the dot: an abbreviation, an initial, a number.
en_no_break_before(CurRev) :-
    en_last_word(CurRev, W), W \== [],
    (   append(W, ".", WD), en_abbreviation(WD, _, _), \+ memberchk(WD, ["etc.", "Inc.", "Ltd.", "Co.", "Corp.", "Jr.", "Sr."])
    ;   memberchk(W, ["e.g", "i.e", "Mt", "St", "Dr", "Mr", "Mrs", "Ms"])
    ;   W = [U], en_upper_letter(U)
    ;   en_all_digits_(W), en_last_word_follows(CurRev)
    ).
en_last_word(CurRev, W) :- en_word_rev(CurRev, WR), reverse(WR, W).
en_word_rev([C|Cs], [C|W]) :- \+ en_space(C), \+ memberchk(C, "(\"“«"), !, en_word_rev(Cs, W).
en_word_rev(_, []).
en_all_digits_([D]) :- en_digit(D).
en_all_digits_([D|Ds]) :- en_digit(D), en_all_digits_(Ds).
%  A number alone at the sentence start ("1. Madde ..."): a list item.
en_last_word_follows(CurRev) :- en_word_rev(CurRev, WR), length(WR, L), length(CurRev, L).

en_flush(_, [], S, S) :- !.
en_flush(B, CurRev, [sub(B, E, Cur)|S], S) :-
    reverse(CurRev, Cur0), en_trim_end(Cur0, Cur), en_byte_len(Cur, L), E is B + L.
en_trim_end(Cs, T) :- reverse(Cs, R), en_drop_sp(R, R1), reverse(R1, T).
en_drop_sp([C|Cs], R) :- en_space(C), !, en_drop_sp(Cs, R).
en_drop_sp(Cs, Cs).
