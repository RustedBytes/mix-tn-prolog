%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(tr_itn, [ tr_itn/3 ]).
:- use_module(lib/tr_chars).
:- use_module(lib/tr_numbers).
:- use_module(lib/tr_lexicon).
:- use_module(tr_tn).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  Turkish inverse normalization: spoken words -> written text.

    tr_itn(+Options, +Chars, -Chars). Options: asr (recognizer output),
    fillers(drop).

    At each word the generators propose written forms for the next few
    words, longest first. A proposal is taken when TN reads it back as the
    same words (lowercase, apostrophes ignored), so the output is always
    something the normalizer says the same way. ASR mode adds proposals TN
    never produces ("iki buçuk", "dokuzu çeyrek geçe", digit-by-digit phone
    numbers); those are taken as they are.

    Number words that are also ordinary words stay words unless a counted
    noun or unit follows: "bir" (a), "yedi" (ate), "altı" (under), "yüz"
    (face), "bin" (get on), "on" ("onu", "onda"); likewise any single number
    word below ten ("üç kardeş", but "üç kişi" -> "3 kişi").
*/

tr_itn(Opts, In0, Out) :-
    tr_clean_input(In0, In),
    ( memberchk(asr, Opts) -> Mode = m(asr, Opts) ; Mode = m(strict, Opts) ),
    itn_items(In, Items0),
    ( memberchk(fillers(drop), Opts) -> itn_drop_fillers(Items0, Items1) ; Items1 = Items0 ),
    ( Mode = m(asr, _) -> itn_repair(Opts, Items1, Items) ; Items = Items1 ),
    itn_go(Mode, [], Items, Parts),
    append(Parts, Out0),
    ( memberchk(punctuate(true), Opts) -> itn_punctuate(Out0, Out) ; Out = Out0 ).

% ---------------------------------------------------------------------------
% ASR repairs before ITN: number words typed without Turkish letters ("bes",
% "dorde", "alti"), and the caller's vocabulary (asr_vocabulary(Words)):
% a word one or two edits away from exactly one vocabulary word becomes it.
% ---------------------------------------------------------------------------

itn_repair(Opts, Is0, Is) :-
    ( memberchk(asr_vocabulary(V0), Opts) -> itn_vocab_keys(V0, V) ; V = [] ),
    itn_repair_(Is0, V, Is).
itn_repair_([], _, []).
itn_repair_([w(O, K)|Is], V, [w(O1, K1)|Os]) :- !,
    (   itn_fold_fix(K, K1) -> O1 = K1
    ;   V \== [], itn_vocab_fix(K, V, K1-O1) -> true
    ;   O1 = O, K1 = K
    ),
    itn_repair_(Is, V, Os).
itn_repair_([I|Is], V, [I|Os]) :- itn_repair_(Is, V, Os).

%  ASCII spelling of a number word or another key word, with a suffix:
%  "bes" -> "beş", "dorde" -> "dörde", "bucukta" -> "buçukta", "kisi" -> "kişi"
itn_fold_fix(K, Fixed) :-
    \+ itn_has_turkish_letter(K), \+ tr_number_word(K), \+ tr_split_number_word(K, _, _),
    itn_fold_target(W), itn_ascii(W, WA), W \== WA,
    (   K == WA -> Fixed = W
    ;   ( St = W ; itn_fold_soft(W, St) ), itn_ascii(St, SA), append(SA, R, K), R = [_|_],
        tr_template(R, T), tr_harmonize(St, T, S2), tr_valid_suffix(W, S2),
        ( St == W -> true ; S2 = [V|_], tr_vowel(V) ),
        append(St, S2, Fixed)
    ), !.
itn_fold_soft("dört", "dörd").
itn_fold_soft("buçuk", "buçuğ").
itn_fold_target(W) :- tr_number_word(W).
itn_fold_target(W) :- member(W, ["buçuk", "çeyrek", "yüzde", "kuruş", "virgül", "geçiyor", "şubat", "mayıs",
    "ağustos", "eylül", "kasım", "aralık", "dördüncü", "üçüncü", "beşinci", "altıncı", "yüzüncü", "kırkıncı",
    "kişi", "gün", "yıl", "öğrenci", "çocuk", "dolar", "kilometre", "saniye", "çarpı", "bölü", "eşittir"]).
itn_has_turkish_letter(K) :- member(C, K), memberchk(C, "çğıöşü"), !.
itn_ascii([], []).
itn_ascii([C|Cs], [A|As]) :- ( itn_ascii_c(C, A0) -> A = A0 ; A = C ), itn_ascii(Cs, As).
itn_ascii_c('ç', c). itn_ascii_c('ğ', g). itn_ascii_c('ı', i). itn_ascii_c('ö', o).
itn_ascii_c('ş', s). itn_ascii_c('ü', u).

%  The one vocabulary word within the edit budget (1 for short words, 2 from 8 letters).
itn_vocab_keys([], []).
itn_vocab_keys([W|Ws], [K-W|Ks]) :- itn_key(W, K), itn_vocab_keys(Ws, Ks).
itn_vocab_fix(K, V, Fixed) :-
    \+ memberchk(K-_, V), length(K, LK), LK >= 4,
    ( LK >= 8 -> Max = 2 ; Max = 1 ),
    itn_ascii(K, KA),
    findall(D-(W-O), ( member(W-O, V), length(W, LW), abs(LW - LK) =< Max, itn_ascii(W, WA),
                       ( KA == WA -> D = 0 ; itn_dist(KA, WA, Max, D) ) ), Ds),
    keysort(Ds, [D1-Fixed|More]), \+ More = [D1-_|_].

%  Damerau-Levenshtein distance (adjacent swaps count 1), failing above Max.
itn_dist(A, B, Max, D) :-
    length(B, LB), numlist_(0, LB, Row0),
    itn_rows(A, 1, B, none, none, Row0, Max, D).
itn_rows([], _, _, _, _, Row, Max, D) :- last(Row, D), D =< Max.
itn_rows([C|Cs], I, B, PC, PPRow, PRow, Max, D) :-
    itn_row(B, 1, C, PC, B, PPRow, PRow, I, [I], RowRev), reverse(RowRev, Row),
    min_list_(Row, Min), Min =< Max,
    I1 is I + 1, itn_rows(Cs, I1, B, C, PRow, Row, Max, D).
%  itn_row(+RestB, +J, +Ci, +Ci-1, +B, +RowI-2, +RowI-1, +I, +AccRev, -RowRev)
itn_row([], _, _, _, _, _, _, _, Acc, Acc).
itn_row([X|Xs], J, C, PC, B, PP, P, I, Acc, Out) :-
    Acc = [Left|_], J1 is J - 1,
    nth0(J, P, Up), nth0(J1, P, Diag),
    ( X == C -> Cost = 0 ; Cost = 1 ),
    V0 is min(min(Up + 1, Left + 1), Diag + Cost),
    (   PP \== none, J >= 2, PC == X, J2 is J - 2, nth0(J2, B, BJ1), BJ1 == C
    ->  nth0(J2, PP, T), V is min(V0, T + 1)
    ;   V = V0
    ),
    J2b is J + 1, itn_row(Xs, J2b, C, PC, B, PP, P, I, [V|Acc], Out).
numlist_(N, M, []) :- N > M, !.
numlist_(N, M, [N|Ns]) :- N1 is N + 1, numlist_(N1, M, Ns).
min_list_([X|Xs], M) :- min_list__(Xs, X, M).
min_list__([], M, M).
min_list__([X|Xs], A, M) :- A1 is min(A, X), min_list__(Xs, A1, M).

% ---------------------------------------------------------------------------
% punctuate(true): a capital first letter and a final "." or "?" (a question
% particle "mı/mi/mu/mü..." or a question word).
% ---------------------------------------------------------------------------

itn_punctuate(Out0, Out) :-
    itn_trim(Out0, O1),
    (   O1 == [] -> Out = []
    ;   O1 = [C|Cs], ( tr_lower_letter(C) -> tr_upper_char(C, U) ; U = C ),
        last(O1, L),
        (   memberchk(L, ".!?…") -> End = []
        ;   itn_question(O1) -> End = "?"
        ;   End = "."
        ),
        append([U|Cs], End, Out)
    ).
itn_trim(Cs, T) :- tr_split_spaces(Cs, Ws), tr_join(" ", Ws, T).
itn_question(Cs) :-
    tr_split_spaces(Cs, Ws0), maplist(itn_key, Ws0, Ws),
    (   member(W, Ws), itn_q_particle(W) -> true
    ;   Ws = [F|_], memberchk(F, ["ne", "neden", "niye", "niçin", "nasıl", "kim", "kime", "kimi", "kimin",
            "nerede", "nereye", "nereden", "hangi", "kaç", "kaçta", "kaçıncı", "nedir", "hani"])
    ;   last(Ws, L), memberchk(L, ["mi", "nedir", "neden", "nasıl", "nerede", "kaç", "kim", "ne"])
    ;   member(W, Ws), member(Q, ["nasıl", "nere", "neden", "niye", "niçin", "kaçta", "kaçıncı", "hangi"]),
        append(Q, _, W)
    ;   Ws = [F|_], member(Q, ["kim", "ne"]), append(Q, R, F), memberchk(R, ["i", "e", "in", "de", "den", "yi", "ye", "yle", "ler"])
    ).
itn_q_particle(W) :-
    member(P, ["mı", "mi", "mu", "mü"]), append(P, R, W),
    memberchk(R, ["", "sın", "sin", "sun", "sün", "yım", "yim", "yum", "yüm", "yız", "yiz", "yuz", "yüz",
                  "sınız", "siniz", "sunuz", "sünüz", "ydı", "ydi", "ydu", "ydü", "ymış", "ymiş", "ymuş", "ymüş"]), !.

% ---------------------------------------------------------------------------
% Items: w(Orig, Key) words, sep(Chars) everything between them. Key is the
% lowercase word without apostrophes; a trailing punctuation mark is a sep.
% ---------------------------------------------------------------------------

itn_items([], []).
itn_items([C|Cs], [I|Is]) :-
    (   itn_word_char(C, Cs)
    ->  itn_word([C|Cs], W, Rest), itn_key(W, K), I = w(W, K)
    ;   itn_sep([C|Cs], S, Rest), I = sep(S)
    ),
    itn_items(Rest, Is).

itn_word_char(C, _) :- tr_letter(C), !.
itn_word_char(C, _) :- tr_digit(C), !.
itn_word_char(C, [N|_]) :- memberchk(C, "%$€₺£+−-"), ( tr_digit(N) ; tr_letter(N) ), !.

itn_word([C|Cs], [C|W], Rest) :- ( tr_letter(C) ; tr_digit(C) ; memberchk(C, "%$€₺£°²³+−-") ), !, itn_word_more(Cs, W, Rest).
itn_word_more([C|Cs], [C|W], Rest) :- ( tr_letter(C) ; tr_digit(C) ; memberchk(C, "°²³") ), !, itn_word_more(Cs, W, Rest).
itn_word_more([S, C|Cs], [S, C|W], Rest) :-
    ( tr_apostrophe(S) ; memberchk(S, ".,:/-") ), ( tr_letter(C) ; tr_digit(C) ), !, itn_word_more(Cs, W, Rest).
itn_word_more(Cs, [], Cs).

itn_sep([C|Cs], [C|S], Rest) :- ( Cs = [N|R1], \+ itn_word_char(N, R1) -> itn_sep(Cs, S, Rest) ; S = [], Rest = Cs ).

itn_key(W, K) :- tr_lower(W, L), exclude_apos(L, K).
exclude_apos([], []).
exclude_apos([C|Cs], K) :- ( tr_apostrophe(C) -> K = K1 ; K = [C|K1] ), exclude_apos(Cs, K1).

itn_drop_fillers([], []).
itn_drop_fillers([w(_, K)|Is], Out) :- tr_filler(K), !,
    ( Is = [sep(S)|Is1], itn_spaces(S) -> itn_drop_fillers(Is1, Out) ; itn_drop_fillers(Is, Out) ).
itn_drop_fillers([I|Is], [I|Os]) :- itn_drop_fillers(Is, Os).

itn_spaces([C]) :- tr_space(C).
itn_spaces([C|Cs]) :- tr_space(C), itn_spaces(Cs).

% ---------------------------------------------------------------------------
% The walk
% ---------------------------------------------------------------------------

itn_go(_, _, [], []).
itn_go(Mode, Prev, [sep(S)|Is], [S|Ps]) :- !, itn_go(Mode, Prev, Is, Ps).
itn_go(Mode, Prev, Is, [Out|Ps]) :-
    itn_run(Is, Os, Ks),
    itn_cands(Mode, Prev, Ks, Cands),
    (   itn_after(Is, Ks, Cands, Len, W0) -> Is = [w(O1, _)|_], itn_case(O1, W0, Out)
    ;   Is = [w(O, _)|_], Len = 1, Out = O
    ),
    itn_drop(Len, Is, Rest),
    length(Used, Len), append(Used, _, Ks),
    reverse(Used, UR), append(UR, Prev, Prev1), Os = Os,
    itn_go(Mode, Prev1, Rest, Ps).

%  "Saat altıda" -> "Saat 6'da": a capital first letter stays.
itn_case([C|_], [L|Ws], [U|Ws]) :- tr_upper_letter(C), tr_lower_letter(L), !, tr_upper_char(L, U).
itn_case(_, W, W).

%  The words from here joined by single spaces (a proposal never crosses
%  punctuation): originals and keys.
itn_run([w(O, K)|Is], [O|Os], [K|Ks]) :-
    (   Is = [sep(S), w(_, _)|_], itn_spaces(S) -> Is = [_|Is1], itn_run(Is1, Os, Ks)
    ;   Os = [], Ks = []
    ).

itn_drop(0, Is, Is) :- !.
itn_drop(1, [w(_, _)|Is], Is) :- !.
itn_drop(N, [w(_, _), sep(_)|Is], Rest) :- N1 is N - 1, itn_drop(N1, Is, Rest).

%  The first proposal (longest first) that passes its check.
itn_after(Is, Ks, Cands, Len, W) :-
    itn_next_word(Is, Ks, Cands, Len, W).
itn_next_word(Is, Ks, Cands, Len, W) :-
    member(c(Len, W, Kind), Cands),
    length(Span, Len), append(Span, After, Ks),
    itn_next_key(Is, Len, Next),
    itn_accept(Kind, Span, After, Next, W), !.

%  The word after the span, even across punctuation (for read-back).
itn_next_key(Is, Len, Next) :-
    itn_drop(Len, Is, Rest),
    ( Rest = [sep(S), w(_, K)|_], itn_spaces(S) -> Next = K ; Next = none ).

itn_accept(t, _, _, _, _) :- !.
itn_accept(c, Span, _, Next, W) :- itn_readback(Span, Next, W).

%  TN of the proposal (and the next word) gives the span (and the next word).
itn_readback(Span, Next, W) :-
    (   Next == none -> In = W, Want0 = Span
    ;   append([W, " ", Next], In), append(Span, [Next], Want0)
    ),
    member(O, [[], [range_style=ile], [letters=tdk], [currency_style=full]]),
    catch(tr_normalize(O, In, Spoken), _, fail),
    itn_words(Spoken, Got),
    (   Got == Want0 -> true
    ;   itn_has_digits(Want0),                                % "5 kilometre" (ASR digits)
        tr_join(" ", Want0, WT), catch(tr_normalize(O, WT, WS), _, fail),
        itn_words(WS, Want), Got == Want
    ), !.
itn_has_digits(Ws) :- member(W, Ws), member(C, W), tr_digit(C), !.

itn_words(Cs, Ws) :- tr_split_spaces(Cs, Ws0), itn_word_keys(Ws0, Ws).
itn_word_keys([], []).
itn_word_keys([W|Ws], Ks) :-
    itn_key(W, K0), itn_strip_punct(K0, K),
    ( K == [] -> Ks = Ks1 ; Ks = [K|Ks1] ), itn_word_keys(Ws, Ks1).
itn_strip_punct(K0, K) :- itn_strip_front(K0, K1), reverse(K1, R1), itn_strip_front(R1, R2), reverse(R2, K).
itn_strip_front([C|Cs], K) :- memberchk(C, ".,;:!?\"«»“”()"), !, itn_strip_front(Cs, K).
itn_strip_front(Cs, Cs).

%  Proposals: c(Len, Written, Kind), longest first, generator order kept.
itn_cands(Mode, Prev, Ks, Cands) :-
    findall(L-c(L, W, K), ( itn_cand(Mode, Prev, Ks, L, W, K), L >= 1 ), Ps0),
    itn_sort_desc(Ps0, Ps), findall(C, member(_-C, Ps), Cands).
itn_sort_desc(Ps0, Ps) :- itn_neg(Ps0, N0), keysort(N0, N1), itn_neg(N1, Ps).
itn_neg([], []).
itn_neg([K-V|T], [K1-V|T1]) :- K1 is -K, itn_neg(T, T1).

% ---------------------------------------------------------------------------
% Quantities: the written number for the words at the front.
%   itn_qty(Ks, Q, Kind, Suf, Rest): Kind = int(N) | dec | scaled(N);
%   Suf: the suffix on the last word (then nothing more belongs to it).
% ---------------------------------------------------------------------------

itn_qty(Ks, Q, Kind, Suf, Rest) :- itn_qty_(Ks, Q, Kind, Suf, Rest).

itn_qty_(Ks, Q, dec, Suf, Rest) :-                     % "üç virgül beş"
    itn_int(Ks, I, [], R1), R1 = ["virgül"|R2],
    itn_frac(R2, F, Suf, Rest),
    number_chars(I, IC), append(IC, [(',')|F], Q).
itn_qty_(Ks, Q, Kind, Suf, Rest) :-
    itn_int(Ks, N, Suf, Rest),
    \+ ( Suf == [], Rest = ["virgül"|_] ),
    itn_int_written(Ks, Rest, N, Q, Kind).
itn_qty_([D|Rest], Q, int(N), Suf, Rest) :-            % "5", "2024'te" (ASR digits)
    itn_digits_word(D, Q, Suf), Q = [_|_], tr_digits_value(Q, N).
itn_qty_([D|Rest], D, dec, [], Rest) :-                % "2,5"
    append(A, [(',')|B], D), A = [_|_], B = [_|_], itn_all_digits(A), itn_all_digits(B).

itn_digits_word(D, Q, Suf) :-
    itn_digit_prefix(D, Q, R), Q \== [],
    ( R == [] -> Suf = [] ; R = [A|Suf], tr_apostrophe(A), Suf \== [] ; Suf = R, tr_lower(R, R), tr_valid_suffix_digits(Q, R) ).
itn_digit_prefix([C|Cs], [C|Q], R) :- tr_digit(C), !, itn_digit_prefix(Cs, Q, R).
itn_digit_prefix(R, [], R).
tr_valid_suffix_digits(Q, R) :- tr_digits_value(Q, N), tr_cardinal_words(N, Ws), last(Ws, L), tr_valid_suffix(L, R).
itn_all_digits([C]) :- tr_digit(C).
itn_all_digits([C|Cs]) :- tr_digit(C), itn_all_digits(Cs).

%  A cardinal at the front, with or without a suffix on its last word;
%  longest first.
itn_int(Ks, N, Suf, Rest) :-
    findall(RL-s(N0, S0, R0), ( itn_int_(Ks, N0, S0, R0), length(R0, RL) ), L0),
    keysort(L0, L1), member(_-s(N, Suf, Rest), L1).
itn_int_(Ks, N, [], Rest) :-
    itn_prefix(Ks, 12, Pre, Rest), phrase(tr_cardinal(N), Pre).
itn_int_(Ks, N, Suf, Rest) :- tr_cardinal_suffixed(N, Suf, Ks, Rest).
itn_int_([D|Rest], N, [], Rest) :- itn_all_digits(D), tr_digits_value(D, N).    % ASR: "3 buçuk"
itn_int_([D, SW|R0], N, Suf, Rest) :-                                            % ASR: "2 bin", "5 milyonda"
    itn_all_digits(D), tr_digits_value(D, K), K < 1000,
    ( SW = "bin", Suf0 = [], S = 1000 ; tr_split_number_word(SW, "bin", Suf0), S = 1000
    ; tr_scale_word(S, SW), Suf0 = [] ; tr_split_number_word(SW, B, Suf0), tr_scale_word(S, B) ),
    N0 is K * S,
    (   Suf0 == [], ( itn_prefix(R0, 12, Pre, Rest), phrase(tr_cardinal(M), Pre), Suf = []
                    ; tr_cardinal_suffixed(M, Suf, R0, Rest) ), M < S, M > 0,
        N is N0 + M
    ;   N = N0, Suf = Suf0, Rest = R0
    ).
itn_prefix(Ks, Max, [W|Pre], Rest) :-
    Max > 0, Ks = [W|Ks1], tr_number_word(W),
    M1 is Max - 1, ( Pre = [], Rest = Ks1 ; itn_prefix(Ks1, M1, Pre, Rest) ).

%  "iki milyon" -> "2 milyon"; 10000 and more with dots; others plain.
itn_int_written(Ks, Rest, N, Q, Kind) :-
    append(Span, Rest, Ks), last(Span, LastW0),
    (   tr_split_number_word(LastW0, LastW, _) -> true ; LastW = LastW0 ),
    (   tr_scale_word(S, LastW), N mod S =:= 0, K is N // S, K < 1000
    ->  number_chars(K, KC), append([KC, " ", LastW], Q), Kind = scaled(N)
    ;   number_chars(N, NC), ( N >= 10000 -> tr_group_digits(NC, Q) ; Q = NC ), Kind = int(N)
    ).

%  Fraction digits after "virgül": zeros one by one, then a number.
itn_frac(["sıfır"|Ks], ['0'|F], Suf, Rest) :- itn_frac(Ks, F, Suf, Rest), F \== [].
itn_frac(Ks, F, Suf, Rest) :- itn_int(Ks, N, Suf, Rest), number_chars(N, F).
itn_frac(Ks, ['0'], Suf, Rest) :- Ks = [W|Rest], tr_split_number_word(W, "sıfır", Suf).
itn_frac(["sıfır"|Rest], ['0'], [], Rest).
itn_frac(Ks, F, [], Rest) :- itn_digit_words(Ks, F, Rest), length(F, L), L > 3.

%  The written form with the suffix: "2024'te", "2 milyonda".
itn_with_suffix(Q, Kind, Suf, W) :-
    (   Suf == [] -> W = Q
    ;   Kind = scaled(_) -> append(Q, Suf, W)
    ;   append([Q, "'", Suf], W)
    ).

% ---------------------------------------------------------------------------
% Generators: itn_cand(Mode, PrevKeys, Keys, Len, Written, Kind)
% ---------------------------------------------------------------------------

itn_cand(m(asr, _), _, Ks, L, W, K) :- itn_asr_cand(Ks, L, W, K).
itn_cand(_, _, Ks, L, W, c) :- itn_url(Ks, L, W).
itn_cand(_, _, Ks, L, W, c) :- itn_line444(Ks, L, W).
itn_cand(_, _, Ks, L, W, c) :- itn_month_year(Ks, L, W).
itn_cand(_, Prev, Ks, L, W, c) :- itn_signed(Prev, Ks, L, W).
itn_cand(m(_, O), _, Ks, L, W, c) :- memberchk(currency_symbols(true), O), itn_money_symbol(Ks, L, W).
itn_cand(_, _, Ks, L, W, c) :- itn_phone(Ks, L, W).
itn_cand(_, _, Ks, L, W, c) :- itn_date(Ks, L, W).
itn_cand(_, _, Ks, L, W, c) :- itn_time(Ks, L, W).
itn_cand(_, _, Ks, L, W, c) :- itn_percent(Ks, L, W).
itn_cand(_, _, Ks, L, W, c) :- itn_money(Ks, L, W).
itn_cand(_, _, Ks, L, W, c) :- itn_unit(Ks, L, W).
itn_cand(_, _, Ks, L, W, c) :- itn_math(Ks, L, W).
itn_cand(_, _, Ks, L, W, c) :- itn_fraction(Ks, L, W).
itn_cand(_, _, Ks, L, W, c) :- itn_ordinal(Ks, L, W).
itn_cand(_, _, Ks, L, W, c) :- itn_range(Ks, L, W).
itn_cand(_, _, Ks, L, W, c) :- itn_year_range(Ks, L, W).
itn_cand(_, _, Ks, L, W, c) :- itn_dotted(Ks, L, W).
itn_cand(_, Prev, Ks, L, W, c) :- itn_plain(Prev, Ks, L, W).
itn_cand(_, _, Ks, L, W, c) :- itn_acronym(Ks, L, W).

itn_len(Ks, Rest, L) :- length(Ks, A), length(Rest, B), L is A - B.

% ---- plain numbers, with the ambiguity policy ---------------------------------------

itn_plain(Prev, Ks, L, W) :-
    itn_qty(Ks, Q, Kind, Suf, Rest),
    itn_len(Ks, Rest, L),
    ( Kind == dec -> true ; itn_plain_ok(Prev, Ks, L, Suf, Rest) ),
    \+ ( L =:= 1, Ks = [K|_], tr_digit_start(K) ),        % already digits
    itn_with_suffix(Q, Kind, Suf, W).
tr_digit_start([C|_]) :- tr_digit(C).

itn_plain_ok(_, _, L, _, _) :- L >= 2, !.
itn_plain_ok(Prev, [W|_], 1, Suf, Rest) :-
    ( Suf == [] -> Base = W ; tr_split_number_word(W, Base, Suf) ),
    Base \== "bir",
    (   itn_risky(Base)
    ->  (   itn_context(Prev) -> true
        ;   Suf == [], itn_counted(Rest)
        )
    ;   true
    ).

%  Number words that are also other words, and those below ten.
itn_risky(B) :- memberchk(B, ["yedi", "altı", "yüz", "bin", "on"]), !.
itn_risky(B) :- tr_digit_word(N, B), N < 10.

%  A counted noun, a unit or a currency next.
itn_counted([N|_]) :- itn_counter_word(N).
itn_counter_word(N) :-
    (   N = [F|_], tr_counter_f(F, C), append(C, _, N) -> true
    ;   itn_unit_word(U, _), append(U, _, N) -> true
    ).

%  "saat dokuzda", "sayfa beş", "sabah yedide"
itn_context([P|_]) :- memberchk(P, ["saat", "sabah", "akşam", "gece", "öğlen", "öğle", "sayfa", "numara",
    "no", "oda", "kat", "sıra", "madde", "bölüm", "kapı", "peron", "hat", "sınıf", "yüzde", "binde"]).

% ---- phone numbers: "sıfır beş yüz otuz iki yüz yirmi üç kırk beş altmış yedi" --------

itn_phone(Ks, L, W) :-
    (   Ks = ["artı", "doksan"|K1] -> Pre = "+90 ", Groups = [3, 3, 2, 2]
    ;   Ks = ["sıfır"|K1], Pre = "0", Groups = [3, 3, 2, 2]
    ),
    itn_groups(Groups, K1, Gs, Suf, Rest),
    itn_len(Ks, Rest, L),
    Gs = [G1|GR], append(Pre, G1, F1), itn_join_groups([F1|GR], W0),
    ( Suf == [] -> W = W0 ; append([W0, "'", Suf], W) ).
itn_groups([N], Ks, [G], Suf, Rest) :- !, itn_group(N, Ks, G, Suf, Rest).
itn_groups([N|Ns], Ks, [G|Gs], Suf, Rest) :- itn_group(N, Ks, G, [], R1), itn_groups(Ns, R1, Gs, Suf, Rest).
itn_group(N, ["sıfır"|Ks], ['0'|G], Suf, Rest) :- N > 1, N1 is N - 1, itn_group(N1, Ks, G, Suf, Rest).
itn_group(N, Ks, G, Suf, Rest) :-
    itn_int(Ks, V, Suf, Rest), number_chars(V, G), length(G, N).
itn_join_groups([G], G).
itn_join_groups([G|Gs], W) :- Gs \== [], itn_join_groups(Gs, W1), append([G, " ", W1], W).

% ---- dates: "on beş mart iki bin yirmi dört" -> "15 Mart 2024" -----------------------

itn_date(Ks, L, W) :-
    phrase(tr_cardinal(D), Ks, [MK|R1]), D >= 1, D =< 31,
    itn_month(MK, M, MSuf),
    number_chars(D, DC), tr_cap(M, MC),
    (   MSuf == [], itn_int(R1, Y, YSuf, Rest), Y >= 1000, Y =< 2200
    ->  number_chars(Y, YC), ( YSuf == [] -> YW = YC ; append([YC, "'", YSuf], YW) ),
        append([DC, " ", MC, " ", YW], W)
    ;   Rest = R1, ( MSuf == [] -> append([DC, " ", MC], W) ; append([DC, " ", MC, "'", MSuf], W) )
    ),
    itn_len(Ks, Rest, L).
itn_month(K, M, Suf) :- tr_month(_, M), append(M, Suf, K), ( Suf == [] -> true ; tr_valid_suffix(M, Suf) ), !.

% ---- times: "saat on dört otuzda" -> "saat 14:30'da" ---------------------------------

itn_time(["saat"|Ks], L, W) :-
    (   itn_int(Ks, H, [], R1), H =< 24, itn_minutes(R1, MC, Suf, Rest)
    ->  number_chars(H, HC), append([HC, ":", MC], T0)
    ;   itn_int(Ks, H, Suf, Rest), H =< 24, number_chars(H, T0)
    ),
    ( Suf == [] -> T = T0 ; append([T0, "'", Suf], T) ),
    append("saat ", T, W),
    itn_len(["saat"|Ks], Rest, L).
%  "sekiz otuzda" -> "8:30'da" (a time needs the suffix without "saat")
itn_time(Ks, L, W) :-
    itn_int(Ks, H, [], R1), H =< 24, R1 \== [],
    itn_len(Ks, R1, LH), LH =< 3,
    itn_minutes(R1, MC, Suf, Rest), Suf \== [],
    number_chars(H, HC), append([HC, ":", MC, "'", Suf], W),
    itn_len(Ks, Rest, L).

itn_minutes(["sıfır"|Ks], ['0', D], Suf, Rest) :- itn_int(Ks, M, Suf, Rest), M =< 9, number_chars(M, [D]).
itn_minutes(Ks, MC, Suf, Rest) :- itn_int(Ks, M, Suf, Rest), M >= 10, M =< 59, number_chars(M, MC).

%  "iki bin yirmi dört iki bin yirmi beş" -> "2024-2025"
itn_year_range(Ks, L, W) :-
    itn_int(Ks, A, [], R1), A >= 1000, A =< 2200,
    itn_int(R1, B, Suf, Rest), B > A, B - A =< 100,
    number_chars(A, AC), number_chars(B, BC),
    ( Suf == [] -> append([AC, "-", BC], W) ; append([AC, "-", BC, "'", Suf], W) ),
    itn_len(Ks, Rest, L).

%  "iki nokta sıfır" -> "2.0", "bir nokta iki nokta üç" -> "1.2.3"
itn_dotted(Ks, L, W) :-
    itn_int(Ks, A, [], ["nokta"|R1]),
    itn_dotted_rest(R1, Parts, Suf, Rest),
    number_chars(A, AC), itn_dot_join([AC|Parts], W0),
    ( Suf == [] -> W = W0 ; append([W0, "'", Suf], W) ),
    itn_len(Ks, Rest, L).
itn_dotted_rest(Ks, [PC|Ps], Suf, Rest) :-
    itn_int(Ks, P, S0, R1), number_chars(P, PC),
    (   S0 == [], R1 = ["nokta"|R2], itn_dotted_rest(R2, Ps, Suf, Rest) -> true
    ;   Ps = [], Suf = S0, Rest = R1
    ).
itn_dot_join([P], P).
itn_dot_join([P|Ps], W) :- Ps \== [], itn_dot_join(Ps, W1), append([P, ".", W1], W).

% ---- web and e-mail: "info et ornek nokta com nokta tr" -> "info@ornek.com.tr" ----

itn_url(Ks, L, W) :-
    itn_url_part(Ks, P1, R1), itn_url_rest(R1, Ps, Rest), Ps = [_|_],
    ( memberchk(s(0'@)-_, Ps) -> true ; memberchk(s(0'.)-_, Ps) ),
    itn_url_text([P1|Ps], W0), append(W0, [], W),
    itn_len(Ks, Rest, L).
itn_url_rest(Ks, [s(C)-P|Ps], Rest) :-
    itn_url_sep(Ks, C, R1), itn_url_part(R1, P, R2), !,
    ( itn_url_rest(R2, Ps, Rest) -> true ; Ps = [], Rest = R2 ).
itn_url_sep(["nokta"|R], 0'., R).
itn_url_sep(["et"|R], 0'@, R).
itn_url_sep(["alt", "çizgi"|R], 0'_, R).
itn_url_sep(["tire"|R], 0'-, R).
itn_url_sep(["slaş"|R], 0'/, R).
itn_url_part(Ks, P, R) :-
    (   itn_int(Ks, N, [], R) -> number_chars(N, P)
    ;   Ks = [P|R], P = [C|_], tr_letter(C), \+ itn_url_sep(Ks, _, _), \+ tr_number_word(P)
    ).
itn_url_text([P], P).
itn_url_text([P, s(C)-Q|Ps], W) :- itn_url_text([Q|Ps], W1), char_code(Ch, C), append([P, [Ch], W1], W).

%  "dört yüz kırk dört sıfır dört yüz kırk dört" -> "444 0 444"
itn_line444(Ks, L, W) :-
    itn_group(3, Ks, ['4', '4', '4'], [], R1), itn_group(1, R1, [D], [], R2), itn_group(3, R2, G3, Suf, Rest),
    append(["444 ", [D], " ", G3], W0), ( Suf == [] -> W = W0 ; append([W0, "'", Suf], W) ),
    itn_len(Ks, Rest, L).

%  "mart iki bin yirmi dört" -> "Mart 2024"
itn_month_year([MK|Ks], L, W) :-
    tr_month(_, MK), itn_int(Ks, Y, Suf, Rest), Y >= 1000, Y =< 2200,
    tr_cap(MK, MC), number_chars(Y, YC),
    ( Suf == [] -> append([MC, " ", YC], W) ; append([MC, " ", YC, "'", Suf], W) ),
    itn_len([MK|Ks], Rest, L).

%  "eksi beş" -> "-5" (not after a number: "on eksi beş" is arithmetic)
itn_signed(Prev, [S|Ks], L, W) :-
    memberchk(S-SC, ["eksi"-('-'), "artı"-('+')]),
    \+ ( Prev = [P|_], ( tr_number_word(P) ; tr_split_number_word(P, _, _) ; itn_all_digits(P) ) ),
    itn_qty(Ks, Q, Kind, Suf, Rest), Kind \= scaled(_),
    itn_with_suffix([SC|Q], Kind, Suf, W),
    itn_len([S|Ks], Rest, L).

%  With currency_symbols(true): "yüz dolar" -> "$100", "elli avro" -> "€50"
itn_money_symbol(Ks, L, W) :-
    itn_qty(Ks, Q, Kind, [], [CW|Rest]), Kind \= scaled(_),
    memberchk(CW-Sym, ["dolar"-('$'), "avro"-'€', "euro"-'€', "sterlin"-'£']),
    W = [Sym|Q], itn_len(Ks, Rest, L).

% ---- percent: "yüzde on beşi" -> "%15'i" ---------------------------------------------

itn_percent([P|Ks], L, W) :-
    memberchk(P-S, ["yüzde"-'%', "binde"-'‰']),
    itn_qty(Ks, Q0, Kind, Suf0, Rest0), Kind \= scaled(_),
    (   Suf0 == [], Kind = int(A), itn_int(Rest0, B, Suf, Rest), B > A
    ->  number_chars(B, BC), append([Q0, "-", BC], Q)
    ;   Q = Q0, Suf = Suf0, Rest = Rest0
    ),
    ( Suf == [] -> W = [S|Q] ; append([[S|Q], "'", Suf], W) ),
    itn_len([P|Ks], Rest, L).

% ---- money: "on iki lira elli kuruşa" -> "12,50 TL'ye" -------------------------------

itn_money(Ks, L, W) :-
    itn_qty(Ks, Q, Kind, [], R0),
    (   R0 = ["türk", "lirası"|R2] -> LSuf = []
    ;   R0 = [LW|R2], append("lira", LSuf, LW)
    ),
    (   LSuf == [], Kind = int(_), itn_int(R2, K, KSuf, R3), K >= 1, K =< 99, R3 = [KW|Rest],
        append("kuruş", KS0, KW), itn_kurus_suffix(KS0, KSuf, Suf)
    ->  ( K < 10 -> KC = ['0'|KC0], number_chars(K, KC0) ; number_chars(K, KC) ),
        append([Q, ",", KC, " TL"], W0)
    ;   Rest = R2, Suf = LSuf, ( LSuf == [] -> true ; tr_valid_suffix("lira", LSuf) ),
        append(Q, " TL", W0)
    ),
    (   Suf == [] -> W = W0
    ;   tr_reharmonize("tele", Suf, S1), append([W0, "'", S1], W)
    ),
    itn_len(Ks, Rest, L).
itn_kurus_suffix(KS0, [], KS0) :- ( KS0 == [] -> true ; tr_valid_suffix("kuruş", KS0) ).

% ---- units: "beş kilometreden" -> "5 km'den", "saatte yüz kilometre" -> "100 km/sa" ------

itn_unit(Ks, L, W) :-
    (   Ks = [S|K1], memberchk(S-SC, ["eksi"-('-'), "artı"-('+')]) -> Sign = [SC] ; K1 = Ks, Sign = [] ),
    itn_qty(K1, Q0, _, [], [UW|Rest]),
    itn_unit_word(U, Wr), append(U, Suf, UW), ( Suf == [] -> true ; tr_valid_suffix(U, Suf) ),
    ( Sign == [] -> true ; U == "derece" ),
    append(Sign, Q0, Q),
    (   Wr = ['°'|_], Suf == [] -> append(Q, Wr, W)
    ;   Wr = ['°'|_] -> append([Q, " ", UW], W)
    ;   Suf == [] -> append([Q, " ", Wr], W)
    ;   append([Q, " ", Wr, "'", Suf], W)
    ),
    itn_len(Ks, Rest, L).
itn_unit(["saatte"|Ks], L, W) :-
    itn_qty(Ks, Q, _, [], [UW|Rest]), itn_unit_word(UW, Wr),
    append([Q, " ", Wr, "/sa"], W), itn_len(["saatte"|Ks], Rest, L).

%  Spoken unit -> written; time units stay words.
itn_unit_word(U, W) :- itn_unit_map(U, W).
itn_unit_map("kilometre", "km"). itn_unit_map("metre", "m"). itn_unit_map("santimetre", "cm").
itn_unit_map("milimetre", "mm"). itn_unit_map("kilogram", "kg"). itn_unit_map("gram", "g").
itn_unit_map("miligram", "mg"). itn_unit_map("litre", "l"). itn_unit_map("mililitre", "ml").
itn_unit_map("metrekare", "m²"). itn_unit_map("metreküp", "m³"). itn_unit_map("kilometrekare", "km²").
itn_unit_map("hektar", "ha"). itn_unit_map("derece", "°"). itn_unit_map("kilovat", "kW").
itn_unit_map("megavat", "MW"). itn_unit_map("kilovatsaat", "kWh"). itn_unit_map("megabayt", "MB").
itn_unit_map("gigabayt", "GB"). itn_unit_map("terabayt", "TB"). itn_unit_map("kilokalori", "kcal").
itn_unit_map("megahertz", "MHz"). itn_unit_map("gigahertz", "GHz"). itn_unit_map("desibel", "dB").
itn_unit_map("milisaniye", "ms"). itn_unit_map("mikrogram", "µg"). itn_unit_map("volt", "V").

% ---- arithmetic: "iki artı iki eşittir dört" -> "2 + 2 = 4" ---------------------------

itn_math(Ks, L, W) :-
    itn_int(Ks, A, [], [OpW|R1]), memberchk(OpW-Op, ["artı"-"+", "eksi"-"-", "çarpı"-"×", "bölü"-"/"]),
    itn_int(R1, B, [], R2),
    number_chars(A, AC), number_chars(B, BC), append([AC, " ", Op, " ", BC], W0),
    (   R2 = ["eşittir"|R3], itn_int(R3, C, [], Rest) -> number_chars(C, CC), append([W0, " = ", CC], W)
    ;   W = W0, Rest = R2
    ),
    itn_len(Ks, Rest, L).

% ---- fractions: "dörtte üç" -> "3/4" ---------------------------------------------------

itn_fraction(Ks0, L, W) :-
    tr_cardinal_suffixed(B, Suf, Ks0, Ks), memberchk(Suf, ["de", "da", "te", "ta"]),
    B >= 3, B \== 100,
    itn_int(Ks, A, ASuf, Rest), A >= 1, A < B,
    number_chars(A, AC), number_chars(B, BC), append([AC, "/", BC], W0),
    ( ASuf == [] -> W = W0 ; append([W0, "'", ASuf], W) ),
    itn_len(Ks0, Rest, L).

% ---- ordinals: "yirmi birinci yüzyıl" -> "21. yüzyıl" ----------------------------------

itn_ordinal(Ks, L, W) :-
    tr_ordinal_suffixed(N, Suf, Ks, Rest),
    itn_len(Ks, Rest, L),
    ( L >= 2 -> true ; N >= 10 -> true ; Suf == [], Rest = [Nx|_], itn_ordinal_noun(Nx) ),
    number_chars(N, NC),
    (   Suf == [], Rest = [_|_] -> append(NC, ".", W)
    ;   length(Sp, L), append(Sp, _, Ks), last(Sp, OW),
        tr_cardinal_words(N, CW), last(CW, CL), itn_ord_written_suffix(CL, OW, S),
        append([NC, "'", S], W)
    ).
%  "üçüncü kat" -> "3. kat": nouns that small ordinals are written as digits before.
itn_ordinal_noun(W) :- memberchk(W, ["kat", "katta", "kattaki", "katında", "sınıf", "sınıfta", "sınıfı", "madde",
    "maddesi", "bölüm", "bölümde", "sayfa", "sayfada", "cadde", "caddede", "sokak", "sokakta", "etap", "tur",
    "turda", "kademe", "dönem", "dönemde", "sezon", "hafta", "haftada", "lig", "ligde", "yüzyıl", "yüzyılda",
    "yüzyılın", "derece", "sırada", "sıra", "paragraf", "fıkra", "bent", "ünite", "blok", "kapı", "peron"]).

%  "birincisi" after "bir" -> "incisi"; "dördüncü" after "dört" -> "üncü"
itn_ord_written_suffix(Base, OW, S) :-
    ( append(Base, S, OW) -> true ; tr_soft_stem(Base, Soft), append(Soft, S, OW) ).

% ---- ranges: "beş altı kişi" -> "5-6 kişi" -------------------------------------------

itn_range(Ks, L, W) :-
    phrase(tr_cardinal(A), Ks, R1), R1 = [N1|_], A >= 1,
    itn_len(Ks, R1, L1), L1 =< 2,
    length(AW, L1), append(AW, _, Ks), append(AW, [N1], AN),
    \+ phrase(tr_cardinal(_), AN), \+ tr_cardinal_suffixed(_, _, AN, []),
    ( R1 = ["ile"|R1b] -> L1b is L1 + 1 ; R1b = R1, L1b = L1 ),
    itn_range_tail(R1b, B, L2, W2), B > A,
    number_chars(A, AC), append([AC, "-", W2], W), L is L1b + L2.
itn_range_tail(R1, B, L2, W2) :-
    (   itn_unit(R1, L2, W2) ; itn_money(R1, L2, W2) ; itn_plain_counted(R1, L2, W2) ),
    itn_int(R1, B, _, _).
itn_plain_counted(R1, L2, W2) :-
    itn_int(R1, B, Suf, Rest), number_chars(B, BC), itn_counted(Rest),
    itn_len(R1, Rest, L2), ( Suf == [] -> W2 = BC ; append([BC, "'", Suf], W2) ).

% ---- acronyms: "te be me mede" -> "TBMM'de", "natoya" -> "NATO'ya" ---------------------

itn_acronym(Ks, L, W) :-
    itn_letters(Ks, Letters, Suf, Rest), Letters = [_, _|_],
    tr_known_acronym(Letters),
    itn_len(Ks, Rest, L),
    ( Suf == [] -> W = Letters ; append([Letters, "'", Suf], W) ).
itn_acronym([K|Rest], 1, W) :-
    K = [F|_], itn_word_acr(A, AL), AL = [F|_], append(AL, Suf, K),
    ( Suf == [] -> W = A ; tr_valid_suffix(AL, Suf), append([A, "'", Suf], W) ),
    Rest = Rest.

itn_letters([K|Ks], [C|Cs], Suf, Rest) :-
    (   itn_letter(K, C), ( Ks = [_|_], itn_letters(Ks, Cs, Suf, Rest) ; Cs = [], Suf = [], Rest = Ks )
    ;   itn_letter(Base, C), append(Base, Suf, K), Suf \== [], tr_valid_suffix(Base, Suf), Cs = [], Rest = Ks
    ).
itn_letter(K, C) :- tr_letter_name(C, K, _), \+ K = [_, ' '|_].
itn_letter(K, C) :- tr_letter_name(C, _, K), \+ K = [_, ' '|_].

itn_word_acr(A, AL) :- itn_wacr(AL, A).
itn_wacr("nato", "NATO"). itn_wacr("aselsan", "ASELSAN"). itn_wacr("roketsan", "ROKETSAN").
itn_wacr("havelsan", "HAVELSAN"). itn_wacr("tübitak", "TÜBİTAK"). itn_wacr("odtü", "ODTÜ").
itn_wacr("botaş", "BOTAŞ"). itn_wacr("toki", "TOKİ"). itn_wacr("tüik", "TÜİK"). itn_wacr("tüsiad", "TÜSİAD").
itn_wacr("müsiad", "MÜSİAD"). itn_wacr("unesco", "UNESCO"). itn_wacr("unicef", "UNICEF").
itn_wacr("nasa", "NASA"). itn_wacr("fifa", "FIFA"). itn_wacr("uefa", "UEFA"). itn_wacr("opek", "OPEC").
itn_wacr("afad", "AFAD"). itn_wacr("iski", "İSKİ"). itn_wacr("tüpraş", "TÜPRAŞ"). itn_wacr("yök", "YÖK").
itn_wacr("kosgeb", "KOSGEB"). itn_wacr("togg", "TOGG"). itn_wacr("türksat", "TÜRKSAT").
itn_wacr("petkim", "PETKİM"). itn_wacr("tedaş", "TEDAŞ"). itn_wacr("kovid", "COVID"). itn_wacr("bist", "BIST").

% ---------------------------------------------------------------------------
% ASR proposals (taken as they are)
% ---------------------------------------------------------------------------

itn_asr_cand(Ks, L, W, t) :- itn_clock(Ks, L, W).
itn_asr_cand(Ks, L, W, t) :- itn_half(Ks, L, W).
itn_asr_cand(Ks, L, W, t) :- itn_digit_run(Ks, L, W).

%  "saat üç buçukta" -> "saat 3:30'da", "dokuzu çeyrek geçe" -> "9:15",
%  "dokuza beş var" -> "8:55", "saat on biri yirmi geçiyor" -> "saat 11:20"
itn_clock(Ks0, L, W) :-
    ( Ks0 = ["saat"|Ks] -> Pre = "saat " ; Ks = Ks0, Pre = [] ),
    itn_clock_(Ks, HM, Suf, Rest),
    ( Pre == [], Suf == [] -> \+ itn_buçuk_plain(Ks) ; true ),
    ( Suf == [] -> T = HM ; append([HM, "'", Suf], T) ),
    append(Pre, T, W), itn_len(Ks0, Rest, L).
itn_buçuk_plain([_, "buçuk"|_]).

itn_clock_(Ks, HM, S, Rest) :-                            % "üç buçuk(ta)"
    itn_int(Ks, H, [], [BW|Rest]), H >= 0, H =< 24,
    itn_buçuk_word(BW, Suf0),
    itn_hm(H, 30, HM), ( Suf0 == [] -> S = [] ; tr_reharmonize("otuz", Suf0, S) ).
itn_clock_(Ks, HM, S, Rest) :-                            % "dokuzu çeyrek geçe"
    itn_hour_case(Ks, H, acc, R1), H >= 1, H =< 24,
    itn_clock_minutes(R1, M, [G|Rest]), memberchk(G, ["geçe", "geçiyor"]),
    itn_hm(H, M, HM), itn_at(G, "geçe", M, S).
itn_clock_(Ks, HM, S, Rest) :-                            % "dokuza çeyrek var"
    itn_hour_case(Ks, H1, dat, R1), H1 >= 1, H1 =< 24,
    itn_clock_minutes(R1, M1, [V|Rest]), memberchk(V, ["var", "kala"]),
    ( H1 =:= 1 -> H = 12 ; H is H1 - 1 ), M is 60 - M1,
    itn_hm(H, M, HM), itn_at(V, "kala", M, S).

%  "geçe", "kala" mean "at": the written time takes the locative ("9:15'te").
itn_at(W, W, M, S) :- !, tr_cardinal_words(M, Ws), last(Ws, L), tr_harmonize(L, ['D', 'A'], S).
itn_at(_, _, _, []).

itn_buçuk_word("buçuk", []).
itn_buçuk_word(W, S) :- append("buçuğ", S, W), S = [V|_], tr_vowel(V).
itn_buçuk_word(W, S) :- append("buçuk", S, W), S = [C|_], \+ tr_vowel(C).

itn_clock_minutes(["çeyrek"|R], 15, R) :- !.
itn_clock_minutes(Ks, M, R) :- itn_int(Ks, M, [], R0), M >= 1, M =< 30, ( R0 = ["dakika"|R] -> true ; R = R0 ).

%  "dokuzu" (acc), "dokuza" (dat): the hour words with a case ending.
itn_hour_case(Ks, H, Case, Rest) :-
    tr_cardinal_suffixed(H, Suf, Ks, Rest),
    ( Case == acc -> memberchk(Suf, ["ı", "i", "u", "ü", "yı", "yi", "yu", "yü"])
    ; memberchk(Suf, ["a", "e", "ya", "ye"]) ).

itn_hm(H, M, HM) :- number_chars(H, HC), ( M < 10 -> MC = ['0'|MC0], number_chars(M, MC0) ; number_chars(M, MC) ), append([HC, ":", MC], HM).

%  "iki buçuk" -> "2,5", "bir buçuk milyon" -> "1,5 milyon", "iki buçuk kilometre" -> "2,5 km"
itn_half(Ks, L, W) :-
    itn_int(Ks, N, [], ["buçuk"|R1]),
    number_chars(N, NC), append(NC, ",5", Q),
    (   R1 = [S, "lira"|Rest], tr_scale_or_bin_w(S) -> append([Q, " ", S, " TL"], W)
    ;   R1 = [S|Rest], tr_scale_or_bin_w(S) -> append([Q, " ", S], W)
    ;   R1 = [UW|Rest], itn_unit_word(U, Wr), U == UW, Wr \= ['°'|_] -> append([Q, " ", Wr], W)
    ;   R1 = [UW|Rest], itn_unit_word("derece", _), UW == "derece" -> append(Q, "°", W)
    ;   R1 = ["lira"|Rest] -> append(Q, " TL", W)
    ;   Rest = R1, W = Q
    ),
    itn_len(Ks, Rest, L).
tr_scale_or_bin_w(S) :- memberchk(S, ["bin", "milyon", "milyar", "trilyon"]).

%  Digit by digit: "sıfır beş üç iki bir iki üç dört beş altı yedi" -> "0532 123 45 67"
itn_digit_run(Ks, L, W) :-
    itn_digit_words(Ks, Ds, Rest), length(Ds, N), N >= 7,
    ( Ds = ['0'|_], N =:= 11 -> split4322(Ds, W) ; W = Ds ),
    itn_len(Ks, Rest, L).
itn_digit_words([K|Ks], [D|Ds], Rest) :-
    tr_digit_word(V, K), number_chars(V, [D]),
    ( itn_digit_words(Ks, Ds, Rest) -> true ; Ds = [], Rest = Ks ).
split4322(Ds, W) :-
    append(A, R1, Ds), length(A, 4), append(B, R2, R1), length(B, 3), append(C, E, R2), length(C, 2),
    append([A, " ", B, " ", C, " ", E], W).
