%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(tr_tokens, [ tr_tokens/2, tr_tokenize_subs/2, tr_sentence_subs/2, tr_byte_len/2 ]).
:- use_module(lib/tr_chars).
:- use_module(lib/tr_lexicon).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  Tokens for the rules: t(w, Letters), t(n, Digits), t(s, Spaces),
    t(p, [Char]) for anything else.

    Public tokenizer (tr_tokenize_subs/2) and sentence splitter
    (tr_sentence_subs/2): sub(ByteStart, ByteStop, Text) items.
*/

tr_tokens([], []).
tr_tokens([C|Cs], [t(T, [C|W])|Ts]) :-
    (   tr_letter(C) -> T = w, tr_run(tr_letter, Cs, W, Rest)
    ;   tr_digit(C) -> T = n, tr_run(tr_digit, Cs, W, Rest)
    ;   tr_space(C) -> T = s, tr_run(tr_space, Cs, W, Rest)
    ;   T = p, W = [], Rest = Cs
    ),
    tr_tokens(Rest, Ts).

tr_run(P, [C|Cs], [C|W], Rest) :- call(P, C), !, tr_run(P, Cs, W, Rest).
tr_run(_, Cs, [], Cs).

% ---------------------------------------------------------------------------
% Public tokenizer: words (with an apostrophe suffix and inner hyphens),
% numbers (with inner . , : / between digits), and single other characters.
% ---------------------------------------------------------------------------

tr_tokenize_subs(Cs, Subs) :- tr_tok_items(Cs, 0, Subs).

tr_tok_items([], _, []).
tr_tok_items([C|Cs], B, Subs) :-
    (   tr_space(C) -> tr_byte_len([C], L), B1 is B + L, tr_tok_items(Cs, B1, Subs)
    ;   tr_tok_one([C|Cs], Tok, Rest), tr_byte_len(Tok, L), B1 is B + L,
        Subs = [sub(B, B1, Tok)|Subs1], tr_tok_items(Rest, B1, Subs1)
    ).

tr_tok_one([C|Cs], [C|W], Rest) :-
    tr_letter(C), !, tr_word_body(Cs, W, Rest).
tr_tok_one([C|Cs], [C|W], Rest) :-
    tr_digit(C), !, tr_num_body(Cs, W, Rest).
tr_tok_one([C|Cs], [C], Cs).

tr_word_body([C|Cs], [C|W], Rest) :- tr_letter(C), !, tr_word_body(Cs, W, Rest).
tr_word_body([A, C|Cs], [A, C|W], Rest) :-
    ( tr_apostrophe(A) ; A == ('-') ), tr_letter(C), !, tr_word_body(Cs, W, Rest).
tr_word_body(Cs, [], Cs).

tr_num_body([C|Cs], [C|W], Rest) :- tr_digit(C), !, tr_num_body(Cs, W, Rest).
tr_num_body([S, C|Cs], [S, C|W], Rest) :-
    memberchk(S, ".,:/"), tr_digit(C), !, tr_num_body(Cs, W, Rest).
tr_num_body([A, C|Cs], [A, C|W], Rest) :-
    tr_apostrophe(A), tr_letter(C), !, tr_word_body(Cs, W, Rest).
tr_num_body(Cs, [], Cs).

tr_byte_len([], 0).
tr_byte_len([C|Cs], N) :-
    char_code(C, K),
    ( K < 0x80 -> L = 1 ; K < 0x800 -> L = 2 ; K < 0x10000 -> L = 3 ; L = 4 ),
    tr_byte_len(Cs, N0), N is N0 + L.

% ---------------------------------------------------------------------------
% Sentences: end at . ! ? … (and runs of them, closing quotes/brackets)
% followed by space and a capital letter, a digit, a quote or the end;
% not after a known abbreviation, a single capital initial, or an
% ordinal number ("5. sınıf" goes on in lowercase anyway).
% ---------------------------------------------------------------------------

tr_sentence_subs(Cs, Subs) :- tr_skip_spaces(Cs, Cs1, B), tr_sent(Cs1, B, [], Subs).

%  tr_sent(+Rest, +ByteStartOfCurrent, +CurrentReversed, -Subs)
tr_sent([], B, Cur, Subs) :- tr_flush(B, Cur, Subs, []).
tr_sent([C|Cs], B, Cur, Subs) :-
    (   memberchk(C, ".!?…"), tr_take_end(Cs, End, Rest), tr_sentence_break(Cur, C, Rest)
    ->  append([C|End], [], E), reverse(E, ER), append(ER, Cur, Cur1),
        tr_flush(B, Cur1, Subs, Subs1),
        reverse(Cur1, CurF), tr_byte_len(CurF, L), B1 is B + L,
        tr_skip_spaces(Rest, Rest1, SpB), B2 is B1 + SpB,
        tr_sent(Rest1, B2, [], Subs1)
    ;   tr_sent(Cs, B, [C|Cur], Subs)
    ).

tr_take_end([C|Cs], [C|E], Rest) :- memberchk(C, ".!?…\"”»)’'"), !, tr_take_end(Cs, E, Rest).
tr_take_end(Cs, [], Cs).

tr_skip_spaces([C|Cs], Rest, N) :- tr_space(C), !, tr_skip_spaces(Cs, Rest, N0), tr_byte_len([C], L), N is N0 + L.
tr_skip_spaces(Cs, Cs, 0).

tr_sentence_break(CurRev, C, Rest) :-
    (   Rest = [] -> true
    ;   Rest = [S|R1], tr_space(S), tr_skip_spaces(R1, [N|_], _),
        ( tr_upper_letter(N) ; tr_digit(N) ; memberchk(N, "\"“«(-–—") )
    ),
    \+ ( C == ('.'), tr_no_break_before(CurRev) ).

%  The word before the dot: an abbreviation, an initial, a number.
tr_no_break_before(CurRev) :-
    tr_last_word(CurRev, W), W \== [],
    (   append(W, ".", WD), tr_abbreviation(WD, _), \+ memberchk(WD, ["vb.", "vs.", "vd."])
    ;   W = [U], tr_upper_letter(U)
    ;   tr_all_digits(W), tr_last_word_follows(CurRev)
    ).
tr_last_word(CurRev, W) :- tr_word_rev(CurRev, WR), reverse(WR, W).
tr_word_rev([C|Cs], [C|W]) :- \+ tr_space(C), \+ memberchk(C, "(\"“«"), !, tr_word_rev(Cs, W).
tr_word_rev(_, []).
tr_all_digits([D]) :- tr_digit(D).
tr_all_digits([D|Ds]) :- tr_digit(D), tr_all_digits(Ds).
%  A number alone at the sentence start ("1. Madde ..."): a list item.
tr_last_word_follows(CurRev) :- tr_word_rev(CurRev, WR), length(WR, L), length(CurRev, L).

tr_flush(_, [], S, S) :- !.
tr_flush(B, CurRev, [sub(B, E, Cur)|S], S) :-
    reverse(CurRev, Cur0), tr_trim_end(Cur0, Cur), tr_byte_len(Cur, L), E is B + L.
tr_trim_end(Cs, T) :- reverse(Cs, R), tr_drop_sp(R, R1), reverse(R1, T).
tr_drop_sp([C|Cs], R) :- tr_space(C), !, tr_drop_sp(Cs, R).
tr_drop_sp(Cs, Cs).
