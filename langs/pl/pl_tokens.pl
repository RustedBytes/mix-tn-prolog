%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(pl_tokens, [ pl_tokens/2, pl_tokenize_subs/2, pl_sentence_subs/2, pl_byte_len/2 ]).
:- use_module(lib/pl_chars).
:- use_module(lib/pl_lexicon).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  Tokens for the rules (Polish): t(w, Letters), t(n, Digits), t(s, Spaces),
    t(p, [Char]) for anything else.

    Public tokenizer (pl_tokenize_subs/2) and sentence splitter
    (pl_sentence_subs/2): sub(ByteStart, ByteStop, Text) items.
*/

pl_tokens([], []).
pl_tokens([C|Cs], [t(T, [C|W])|Ts]) :-
    (   pl_letter(C) -> T = w, pl_run(pl_letter, Cs, W, Rest)
    ;   pl_digit(C) -> T = n, pl_run(pl_digit, Cs, W, Rest)
    ;   pl_space(C) -> T = s, pl_run(pl_space, Cs, W, Rest)
    ;   T = p, W = [], Rest = Cs
    ),
    pl_tokens(Rest, Ts).

pl_run(P, [C|Cs], [C|W], Rest) :- call(P, C), !, pl_run(P, Cs, W, Rest).
pl_run(_, Cs, [], Cs).

% ---------------------------------------------------------------------------
% Public tokenizer: words (with an apostrophe suffix and inner hyphens),
% numbers (with inner . , : / between digits), and single other characters.
% ---------------------------------------------------------------------------

pl_tokenize_subs(Cs, Subs) :- pl_tok_items(Cs, 0, Subs).

pl_tok_items([], _, []).
pl_tok_items([C|Cs], B, Subs) :-
    (   pl_space(C) -> pl_byte_len([C], L), B1 is B + L, pl_tok_items(Cs, B1, Subs)
    ;   pl_tok_one([C|Cs], Tok, Rest), pl_byte_len(Tok, L), B1 is B + L,
        Subs = [sub(B, B1, Tok)|Subs1], pl_tok_items(Rest, B1, Subs1)
    ).

pl_tok_one([C|Cs], [C|W], Rest) :-
    pl_letter(C), !, pl_word_body(Cs, W, Rest).
pl_tok_one([C|Cs], [C|W], Rest) :-
    pl_digit(C), !, pl_num_body(Cs, W, Rest).
pl_tok_one([C|Cs], [C], Cs).

pl_word_body([C|Cs], [C|W], Rest) :- pl_letter(C), !, pl_word_body(Cs, W, Rest).
pl_word_body([A, C|Cs], [A, C|W], Rest) :-
    ( pl_apostrophe(A) ; A == ('-') ), pl_letter(C), !, pl_word_body(Cs, W, Rest).
pl_word_body(Cs, [], Cs).

pl_num_body([C|Cs], [C|W], Rest) :- pl_digit(C), !, pl_num_body(Cs, W, Rest).
pl_num_body([S, C|Cs], [S, C|W], Rest) :-
    memberchk(S, ".,:/"), pl_digit(C), !, pl_num_body(Cs, W, Rest).
pl_num_body([A, C|Cs], [A, C|W], Rest) :-
    pl_apostrophe(A), pl_letter(C), !, pl_word_body(Cs, W, Rest).
pl_num_body(Cs, [], Cs).

pl_byte_len([], 0).
pl_byte_len([C|Cs], N) :-
    char_code(C, K),
    ( K < 0x80 -> L = 1 ; K < 0x800 -> L = 2 ; K < 0x10000 -> L = 3 ; L = 4 ),
    pl_byte_len(Cs, N0), N is N0 + L.

% ---------------------------------------------------------------------------
% Sentences: end at . ! ? … (and runs of them, closing quotes/brackets)
% followed by space and a capital letter, a digit, a quote or the end;
% not after a known abbreviation, a single capital initial, or an
% ordinal number ("5. miejsce" goes on in lowercase anyway).
% ---------------------------------------------------------------------------

pl_sentence_subs(Cs, Subs) :- pl_skip_spaces(Cs, Cs1, B), pl_sent(Cs1, B, [], Subs).

%  pl_sent(+Rest, +ByteStartOfCurrent, +CurrentReversed, -Subs)
pl_sent([], B, Cur, Subs) :- pl_flush(B, Cur, Subs, []).
pl_sent([C|Cs], B, Cur, Subs) :-
    (   memberchk(C, ".!?…"), pl_take_end(Cs, End, Rest), pl_sentence_break(Cur, C, Rest)
    ->  append([C|End], [], E), reverse(E, ER), append(ER, Cur, Cur1),
        pl_flush(B, Cur1, Subs, Subs1),
        reverse(Cur1, CurF), pl_byte_len(CurF, L), B1 is B + L,
        pl_skip_spaces(Rest, Rest1, SpB), B2 is B1 + SpB,
        pl_sent(Rest1, B2, [], Subs1)
    ;   pl_sent(Cs, B, [C|Cur], Subs)
    ).

pl_take_end([C|Cs], [C|E], Rest) :- memberchk(C, ".!?…\"”“»)’'"), !, pl_take_end(Cs, E, Rest).
pl_take_end(Cs, [], Cs).

pl_skip_spaces([C|Cs], Rest, N) :- pl_space(C), !, pl_skip_spaces(Cs, Rest, N0), pl_byte_len([C], L), N is N0 + L.
pl_skip_spaces(Cs, Cs, 0).

pl_sentence_break(CurRev, C, Rest) :-
    (   Rest = [] -> true
    ;   Rest = [S|R1], pl_space(S), pl_skip_spaces(R1, [N|_], _),
        ( pl_upper_letter(N) ; pl_digit(N) ; memberchk(N, "\"„“«(-–—") )
    ),
    \+ ( C == ('.'), pl_no_break_before(CurRev) ).

%  The word before the dot: an abbreviation, an initial, a number.
pl_no_break_before(CurRev) :-
    pl_last_word(CurRev, W), W \== [],
    (   append(W, ".", WD), pl_abbreviation(WD, _, _), \+ memberchk(WD, ["itd.", "itp.", "n.e.", "p.n.e.", "br.", "b.r.", "ub.r."])
    ;   memberchk(W, ["s", "ul", "al", "pl", "np", "tj", "tzn", "tzw", "m.in", "ok", "godz", "tys", "mln", "mld", "św", "prof", "inż", "ks", "gen"])
    ;   W = [U], pl_upper_letter(U)
    ;   pl_all_digits_(W), pl_last_word_follows(CurRev)
    ).
pl_last_word(CurRev, W) :- pl_word_rev(CurRev, WR), reverse(WR, W).
pl_word_rev([C|Cs], [C|W]) :- \+ pl_space(C), \+ memberchk(C, "(\"„“«"), !, pl_word_rev(Cs, W).
pl_word_rev(_, []).
pl_all_digits_([D]) :- pl_digit(D).
pl_all_digits_([D|Ds]) :- pl_digit(D), pl_all_digits_(Ds).
%  A number alone at the sentence start ("1. Wstęp ..."): a list item.
pl_last_word_follows(CurRev) :- pl_word_rev(CurRev, WR), length(WR, L), length(CurRev, L).

pl_flush(_, [], S, S) :- !.
pl_flush(B, CurRev, [sub(B, E, Cur)|S], S) :-
    reverse(CurRev, Cur0), pl_trim_end(Cur0, Cur), pl_byte_len(Cur, L), E is B + L.
pl_trim_end(Cs, T) :- reverse(Cs, R), pl_drop_sp(R, R1), reverse(R1, T).
pl_drop_sp([C|Cs], R) :- pl_space(C), !, pl_drop_sp(Cs, R).
pl_drop_sp(Cs, Cs).
