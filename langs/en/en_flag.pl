%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(en_flag, [ en_flag/2 ]).
:- use_module(lib/en_chars).
:- use_module(lib/en_numbers).
:- use_module(lib/en_lexicon).
:- use_module(en_tokens).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  The judgement calls English normalization makes.

    en_flag(+Chars, -Spans): span(Start, Stop, Text, Reason, Category, Severity),
    UTF-8 byte offsets. Categories:
      year_or_number      a four-digit number read as a year (or not)
      date_order          "03/04/2024": month first assumed (date_order option)
      abbreviation        "Dr." doctor/drive, "St." saint/street
      roman_numeral       "Henry VIII" (the eighth) / "World War II" (two)
      unknown_acronym     spelled letter by letter
      range_or_score      "3-1", "5-10": read "three to one"
      currency_symbol     "$": US dollars assumed
      unit_or_word        a one-letter unit ("m", "s", "g") after a number
*/

en_flag(In, Spans) :- en_tokens(In, Toks), offsets(Toks, 0, OT), scan(OT, [], Spans).

offsets([], _, []).
offsets([t(T, C)|Ts], B, [o(T, C, B, E)|Os]) :- en_byte_len(C, L), E is B + L, offsets(Ts, E, Os).

scan([], _, []).
scan(Ts, PW, Spans) :-
    Ts = [T|Rest],
    (   rule(PW, Ts, Len, Reason, Cat, Sev)
    ->  length(Span, Len), append(Span, After, Ts), Span = [o(_, _, S, _)|_], last(Span, o(_, _, _, E)),
        text(Span, Text), Spans = [span(S, E, Text, Reason, Cat, Sev)|Spans1], scan(After, PW, Spans1)
    ;   ( T = o(w, W, _, _) -> en_lower(W, PW1) ; T = o(s, _, _, _) -> PW1 = PW ; PW1 = [] ),
        scan(Rest, PW1, Spans)
    ).
text([], []).
text([o(_, C, _, _)|Os], T) :- text(Os, T1), append(C, T1, T).

rule(_, [o(n, A, _, _), o(p, [S], _, _), o(n, B, _, _), o(p, [S], _, _), o(n, Y, _, _)|_], 5,
     "month and day could be swapped; month first assumed for \"/\"", date_order, warning) :-
    S == ('/'), length(Y, LY), memberchk(LY, [2, 4]), number_chars(X, A), number_chars(Z, B), X =< 12, Z =< 12, X =\= Z.
rule(_, [o(n, D, _, _)|R], 1, "four-digit number: year or quantity", year_or_number, info) :-
    length(D, 4), number_chars(N, D), N >= 1100, N =< 2099, \+ R = [o(p, [(',')], _, _), o(n, _, _, _)|_],
    \+ R = [o(p, [('/')], _, _)|_], \+ R = [o(p, [('-')], _, _), o(n, _, _, _)|_].
rule(_, [o(w, W, _, _), o(p, [('.')], _, _)|_], 2, "\"Dr.\"/\"St.\": title before a name, street after one", abbreviation, info) :-
    memberchk(W, ["Dr", "St"]).
rule(_, [o(w, W, _, _)|_], 1, "Roman numeral: \"the Nth\" after a name, a number after war, chapter...", roman_numeral, info) :-
    W = [_, _|_], en_roman(W, _).
rule(_, [o(n, A, _, _), o(p, [D], _, _), o(n, B, _, _)|_], 3, "read as \"to\" (a range or a score)", range_or_score, info) :-
    memberchk(D, "-–"), length(A, LA), LA =< 3, length(B, LB), LB =< 3.
rule(_, [o(p, [('$')], _, _), o(n, _, _, _)|_], 2, "\"$\" read as US dollars", currency_symbol, info).
rule(_, [o(n, _, _, _), o(s, _, _, _), o(w, U, _, _)|R], 3, "one-letter unit after a number", unit_or_word, warning) :-
    memberchk(U, ["m", "s", "g", "t", "h", "l", "K", "V", "W"]), \+ R = [o(w, _, _, _)|_].
rule(_, [o(w, W, _, _)|_], 1, "all capitals: spelled letter by letter", unknown_acronym, info) :-
    W = [_, _|_], en_all_upper(W), \+ en_word_acronym(W, _), \+ en_known_acronym(W), \+ en_roman(W, _),
    \+ en_unit(W, _, _), \+ en_currency(W, _, _, _, _).
