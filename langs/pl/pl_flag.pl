%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(pl_flag, [ pl_flag/2 ]).
:- use_module(lib/pl_chars).
:- use_module(lib/pl_numbers).
:- use_module(lib/pl_lexicon).
:- use_module(pl_tokens).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  The judgement calls Polish normalization makes.

    pl_flag(+Chars, -Spans): span(Start, Stop, Text, Reason, Category, Severity),
    UTF-8 byte offsets. Categories:
      case_by_preposition   "w 5 ...", "na 5 ...", "o 5 ...", "z 5 ...": a case chosen for a
                            preposition that takes more than one
      gender_guess          1-4 before a noun whose gender was guessed from its ending
      masculine_personal    a number before a noun in -ów/-ych that is not a known
                            masculine personal noun ("pięć" not "pięciu")
      ordinal_or_cardinal   "21 lat", "w 2024 roku", "na 3 piętrze": count or ordinal
      date_case             "15 marca" without a preposition: genitive assumed
      date_order            "05.06.2024": day first assumed
      roman_numeral         "Jan Paweł II", "XXI wiek", "rozdział IV"
      abbreviation          "dr" (doktor or drogi), "s." (strona or sekunda), "os." (osiedle or osób)
      unknown_acronym       spelled letter by letter
      range_or_score        "3-1", "5–7", "3:1"
      foreign_word          read from the lexicon
    Severity: warning | info.
*/

pl_flag(In, Spans) :- pl_tokens(In, Toks), fl_offsets(Toks, 0, OT), fl_scan(OT, [], Spans).

fl_offsets([], _, []).
fl_offsets([t(T, C)|Ts], B, [o(T, C, B, E)|Os]) :- pl_byte_len(C, L), E is B + L, fl_offsets(Ts, E, Os).

%  fl_scan(Tokens, PrevWordLower, Spans)
fl_scan([], _, []).
fl_scan(Ts, PW, Spans) :-
    Ts = [T|Rest],
    (   fl_rule(PW, Ts, Len, Reason, Cat, Sev)
    ->  length(Span, Len), append(Span, After, Ts), Span = [o(_, _, S, _)|_], last(Span, o(_, _, _, E)),
        fl_text(Span, Text), Spans = [span(S, E, Text, Reason, Cat, Sev)|Spans1],
        fl_scan(After, PW, Spans1)
    ;   ( T = o(w, W, _, _) -> pl_fold(W, PW1) ; T = o(s, _, _, _) -> PW1 = PW ; PW1 = [] ),
        fl_scan(Rest, PW1, Spans)
    ).
fl_text([], []).
fl_text([o(_, C, _, _)|Os], T) :- fl_text(Os, T1), append(C, T1, T).

fl_nw(T, W) :- ( T = [o(s, _, _, _), o(w, W0, _, _)|_] -> true ; T = [o(w, W0, _, _)|_] ), pl_fold(W0, W).
fl_month(W) :- pl_month(_, _, W), !.

fl_rule(_, [o(n, DD, _, _), o(p, [S], _, _), o(n, MM, _, _), o(p, [S], _, _), o(n, YY, _, _)|_], 5,
     "day and month could be swapped; day first assumed", date_order, warning) :-
    memberchk(S, "./"), length(YY, 4),
    number_chars(D, DD), number_chars(M, MM), D =< 12, M =< 12, D =\= M.
fl_rule(PW, [o(n, D, _, _)|R], 1, "day of month read in the genitive (\"piętnastego\")", date_case, info) :-
    \+ ( PW \== [], pl_prep_case(PW, _) ), \+ memberchk(PW, ["w", "we"]), number_chars(N, D), N =< 31,
    fl_nw(R, W), fl_month(W).
fl_rule(_, [o(n, D, _, _)|R], 1, R0, ordinal_or_cardinal, info) :-
    fl_nw(R, W), ( append("rok", _, W) ; append("lat", _, W) ; append("wiek", _, W) ; append("piętr", _, W) ; append("klas", _, W) ),
    number_chars(N, D),
    ( N >= 1000 -> R0 = "read as a year (ordinal)" ; R0 = "read as a count unless the noun's form cannot follow one" ).
fl_rule(PW, [o(n, D, _, _)|R], 1, Reason, case_by_preposition, warning) :-
    memberchk(PW, ["w", "we", "na", "o", "po", "z", "ze", "za"]),
    D = [_|_], \+ ( fl_nw(R, W), fl_month(W) ),
    append(["case chosen for \"", PW, "\" (it takes more than one)"], Reason).
fl_rule(_, [o(n, D, _, _)|R], 1, "number before a noun in -ów/-ych: masculine personal form only for known nouns", masculine_personal, info) :-
    number_chars(N, D), N >= 2, fl_nw(R, W), ( append(_, "ów", W) ; append(_, "ych", W) ),
    \+ pl_mp_noun(W), \+ fl_unit_like(R), \+ pl_counter(W).
fl_rule(_, [o(n, D, _, _)|R], 1, "1-4: gender guessed from the noun", gender_guess, info) :-
    number_chars(N, D), L1 is N mod 10, memberchk(L1, [1, 2, 3, 4]), N mod 100 =\= 11, ( N =:= 1 ; L1 >= 2 ),
    fl_nw(R, W), \+ fl_unit_like(R), W = [_, _|_], \+ pl_counter(W),
    ( N =:= 1 -> ( last(W, E), \+ memberchk(E, "ao") ) ; \+ pl_fem_plural(W) ).
fl_rule(_, [o(w, W, _, _)|R], 1, Reason, roman_numeral, info) :-
    W = [_, _|_], pl_roman(W, N), N > 0, \+ R = [o(p, [('-')], _, _)|_],
    ( fl_nw(R, NW), ( append("wiek", _, NW) ; NW == "w" ) -> Reason = "Roman numeral read as an ordinal with the noun"
    ; Reason = "Roman numeral: ordinal (capitalized after a name)" ).
fl_rule(_, [o(w, Dr, _, _)|_], 1, "\"dr\": doktor before a name", abbreviation, info) :- pl_fold(Dr, "dr").
fl_rule(_, [o(w, "s", _, _), o(p, [('.')], _, _)|_], 2, "\"s.\": strona before a number", abbreviation, info).
fl_rule(_, [o(w, "os", _, _), o(p, [('.')], _, _)|_], 2, "\"os.\": osiedle before a name, osób after a number", abbreviation, info).
fl_rule(_, [o(n, A, _, _), o(p, [D], _, _), o(n, B, _, _)|_], 3, "read as a range or a score", range_or_score, info) :-
    memberchk(D, "-–:"), length(A, LA), LA =< 4, length(B, LB), LB =< 4,
    \+ ( D == (':'), length(B, 2) ).
fl_rule(_, [o(w, W, _, _)|_], 1, "all capitals: spelled letter by letter", unknown_acronym, info) :-
    W = [_, _|_], pl_all_upper(W), \+ pl_word_acronym(W, _), \+ pl_known_acronym(W), \+ pl_roman(W, _),
    \+ pl_unit(W, _), \+ pl_currency(W, _, _).
fl_rule(_, [o(w, W, _, _)|_], 1, "foreign word read from the lexicon", foreign_word, info) :-
    pl_lower(W, L), pl_foreign(L, _).

fl_unit_like(R) :- ( R = [o(s, _, _, _), o(w, W, _, _)|_] ; R = [o(w, W, _, _)|_] ), ( pl_unit(W, _) ; pl_currency(W, _, _) ), !.
