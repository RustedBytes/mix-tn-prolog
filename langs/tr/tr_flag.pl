%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(tr_flag, [ tr_flag/2 ]).
:- use_module(lib/tr_chars).
:- use_module(lib/tr_numbers).
:- use_module(lib/tr_lexicon).
:- use_module(tr_tokens).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  The places where normalization made a judgement call.

    tr_flag(+Chars, -Spans): span(Start, Stop, Text, Reason, Category, Severity),
    UTF-8 byte offsets. Categories:
      ordinal_or_sentence_end  "5. Sonra": number + full stop, or an ordinal?
      ordinal_by_noun_list     "1. Dünya": ordinal because of the noun list
      time_or_number           "13.00": read as a time without "saat"
      range_or_score           "3-1": read as two numbers
      date_order               "05.06.2024": day first assumed
      roman_numeral            "Faz II", "IV. Murat"
      unknown_acronym          spelled letter by letter
      decimal_point            "2.5 kg": the dot taken as a decimal comma
      currency_symbol          "$": dollar assumed
      phone_number             digit groups read as a phone number
      foreign_word             a foreign word read from the lexicon
    Severity: warning (could easily be wrong) | info (usually right).
*/

tr_flag(In, Spans) :-
    tr_tokens(In, Toks), fl_offsets(Toks, 0, OT),
    fl_scan(OT, start, Spans).

%  Tokens with byte offsets: o(Type, Chars, Start, Stop)
fl_offsets([], _, []).
fl_offsets([t(T, C)|Ts], B, [o(T, C, B, E)|Os]) :- tr_byte_len(C, L), E is B + L, fl_offsets(Ts, E, Os).

fl_scan([], _, []).
fl_scan(Ts, Prev, Spans) :-
    Ts = [T|Rest],
    (   fl_rule(Prev, Ts, Len, Reason, Cat, Sev)
    ->  length(Span, Len), append(Span, After, Ts), Span = [o(_, _, S, _)|_], last(Span, o(_, _, _, E)),
        fl_text(Span, Text), Spans = [span(S, E, Text, Reason, Cat, Sev)|Spans1],
        last(Span, LT), fl_scan(After, LT, Spans1)
    ;   ( T = o(s, _, _, _) -> Prev1 = Prev ; Prev1 = T ),
        fl_scan(Rest, Prev1, Spans)
    ).

fl_text([], []).
fl_text([o(_, C, _, _)|Os], T) :- fl_text(Os, T1), append(C, T1, T).

fl_rule(_, [o(n, DD, _, _), o(p, [S], _, _), o(n, MM, _, _), o(p, [S], _, _), o(n, YY, _, _)|_], 5,
        "day and month could be swapped; day first assumed", date_order, warning) :-
    memberchk(S, "./"), length(YY, LY), memberchk(LY, [2, 4]),
    tr_digits_value(DD, D), tr_digits_value(MM, M), D =< 12, M =< 12, D =\= M.
fl_rule(Prev, [o(n, D, _, _), o(p, [('.')], _, _), o(s, _, _, _), o(w, [C|W], _, _)|_], 2, R, Cat, Sev) :-
    \+ fl_after_number(Prev), tr_upper_letter(C),
    (   tr_ordinal_noun([C|W]) -> R = "read as an ordinal before a noun in the list", Cat = ordinal_by_noun_list, Sev = info
    ;   Prev == start -> R = "read as an ordinal (list item at the start)", Cat = ordinal_or_sentence_end, Sev = warning
    ;   tr_digits_value(D, _), R = "read as a number ending the sentence; could be an ordinal", Cat = ordinal_or_sentence_end, Sev = warning
    ).
fl_rule(Prev, [o(n, HH, _, _), o(p, [('.')], _, _), o(n, MM, _, _)|Rest], 3, R, time_or_number, warning) :-
    length(HH, LH), LH =< 2, length(MM, 2), tr_digits_value(HH, H), tr_digits_value(MM, M), H =< 23, M =< 59,
    \+ ( Prev = o(w, PW, _, _), tr_lower(PW, "saat") ),
    \+ ( Rest = [o(p, [A], _, _), o(w, _, _, _)|_], tr_apostrophe(A) ),
    \+ Rest = [o(p, [('.')], _, _), o(n, _, _, _)|_],
    ( memberchk(MM, ["00", "15", "30", "45"]) ; HH = ['0', _] ),
    R = "read as a time of day without \"saat\"".
fl_rule(_, [o(n, A, _, _), o(p, [D], _, _), o(n, B, _, _)|Rest], 3, "read as two numbers (a range or a score)", range_or_score, info) :-
    memberchk(D, "-–"), \+ Rest = [o(p, [D], _, _), o(n, _, _, _)|_],
    length(A, LA), LA =< 4, length(B, LB), LB =< 4.
fl_rule(_, [o(w, W, _, _)|Rest], 1, R, roman_numeral, info) :-
    W = [_|_], tr_roman(W, N), N > 1,
    ( Rest = [o(p, [('.')], _, _)|_] -> R = "Roman numeral read as an ordinal" ; W = [_, _|_], R = "Roman numeral read as a number" ).
fl_rule(_, [o(w, W, _, _)|_], 1, "all capitals: spelled letter by letter", unknown_acronym, info) :-
    W = [_, _|_], tr_all_upper(W),
    \+ tr_word_acronym(W, _), \+ tr_known_acronym(W), \+ tr_roman(W, _).
fl_rule(_, [o(n, _, _, _), o(p, [('.')], _, _), o(n, F, _, _), o(s, _, _, _), o(w, U, _, _)|_], 3,
        "decimal point read as a decimal comma", decimal_point, warning) :-
    length(F, LF), LF =< 2, ( tr_unit(U, _, _) ; tr_currency(U, _, _, _) ).
fl_rule(_, [o(p, [('$')], _, _), o(n, _, _, _)|_], 2, "\"$\" read as US dollar", currency_symbol, info).
fl_rule(_, [o(n, G, _, _), o(s, _, _, _), o(n, _, _, _), o(s, _, _, _), o(n, _, _, _), o(s, _, _, _), o(n, _, _, _)|_], 7,
        "digit groups read as a phone number", phone_number, info) :-
    G = ['0'|_], length(G, 4).
fl_rule(_, [o(w, W, _, _)|_], 1, "foreign word read from the lexicon", foreign_word, info) :-
    tr_lower(W, L), fl_latin_i(L, K), tr_foreign(K, _).

fl_after_number(o(n, _, _, _)).
fl_latin_i([], []).
fl_latin_i([C|Cs], [D|Ds]) :- ( C == 'ı' -> D = i ; D = C ), fl_latin_i(Cs, Ds).
