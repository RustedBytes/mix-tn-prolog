%% BEGIN SWI HEADER
:- encoding(utf8).
:- module(mix_lang, [ mx_segments/3, mx_segments_text/3, mx_drop_fillers/2, mx_punctuate/3,
                      mx_tokenize_subs/2, mx_sentence_subs/2, mx_opt/3, mx_byte_len/2 ]).
:- set_prolog_flag(double_quotes, chars).
%% END SWI HEADER
/*  Language segmentation for code-switched text: which stretches of a text
    are Ukrainian, Russian, Turkish, English or Polish.

    mx_segments(+Options, +Chars, -Pieces)
        Pieces, in order, cover the text:
          seg(Lang, ByteStart, ByteStop, Chars, Evidence)   a stretch in one language
          gap(ByteStart, ByteStop, Chars)                   the spaces between two stretches
        Evidence is true when some word of the stretch points to its language
        on its own, false when the language came from the context or the default.
    Options (Key=Value):
        languages=[uk,ru,tr,en,pl]   the languages that may occur (fewer is more accurate)
        default_language=L           for text with no evidence (default: the first language)
        foreign_words=switch|host    switch: Latin words inside Cyrillic text are their own
                                     stretch; host: a word or two stay in the Cyrillic
                                     language, whose lexicon reads them ("Google" -> "гугл")

    How: every word gets a cost for every language from its script, its letters
    (і ї є ґ, ы э ъ ё, ą ę ł ś ż, ğ ı ş), apostrophes, endings and function
    words; the cheapest labelling of the word sequence is found with a penalty
    for every switch (Viterbi), smaller across a sentence end. Numbers, symbols
    and punctuation between two words of different languages go with the next
    word ("paid 100 złotych"), unless a comma or a sentence end follows them
    ("paid 100, потом ..."): that keeps a number with the noun it agrees with.
*/

mx_opt(O, K, V) :- memberchk(K=V0, O), !, V = V0.
mx_opt(O, languages, Ls) :- !, ( memberchk(languages(Ls0), O) -> Ls = Ls0 ; Ls = [uk, ru, tr, en, pl] ).
mx_opt(O, default_language, L) :- !, mx_opt(O, languages, [L|_]).
mx_opt(_, foreign_words, switch).

% ---------------------------------------------------------------------------
% Characters
% ---------------------------------------------------------------------------

mx_letter(C) :- char_code(C, K),
    (   K >= 0'a, K =< 0'z -> true ; K >= 0'A, K =< 0'Z -> true
    ;   K >= 0xC0, K =< 0x24F, K =\= 0xD7, K =\= 0xF7 -> true
    ;   K >= 0x400, K =< 0x4FF -> true
    ;   K >= 0x370, K =< 0x3FF
    ).
mx_cyr(C) :- char_code(C, K), K >= 0x400, K =< 0x4FF.
mx_lat(C) :- mx_letter(C), \+ mx_cyr(C), char_code(C, K), \+ ( K >= 0x370, K =< 0x3FF ).
mx_digit(C) :- char_code(C, K), K >= 0'0, K =< 0'9.
mx_space(C) :- memberchk(C, [' ', '\t', '\n', '\r', '\x00A0\', '\x202F\', '\x2009\']).
mx_apos(C) :- memberchk(C, ['\'', '’', 'ʼ']).

mx_lower_char(C, L) :- char_code(C, K), mx_lower_code(K, K1), char_code(L, K1).
mx_lower_code(K, L) :-
    (   K >= 0'A, K =< 0'Z -> L is K + 32
    ;   K >= 0xC0, K =< 0xDE, K =\= 0xD7 -> L is K + 32
    ;   K =:= 0x130 -> L = 0'i
    ;   K >= 0x100, K =< 0x137, K mod 2 =:= 0 -> L is K + 1
    ;   K >= 0x139, K =< 0x148, K mod 2 =:= 1 -> L is K + 1
    ;   K >= 0x14A, K =< 0x177, K mod 2 =:= 0 -> L is K + 1
    ;   K >= 0x179, K =< 0x17E, K mod 2 =:= 1 -> L is K + 1
    ;   K >= 0x410, K =< 0x42F -> L is K + 32
    ;   K >= 0x400, K =< 0x40F -> L is K + 80
    ;   K =:= 0x490 -> L = 0x491
    ;   L = K
    ).
mx_upper_char(C, U) :- char_code(C, K), mx_upper_code(K, K1), char_code(U, K1).
mx_upper_code(K, U) :-
    (   K >= 0'a, K =< 0'z -> U is K - 32
    ;   K >= 0xE0, K =< 0xFE, K =\= 0xF7 -> U is K - 32
    ;   K >= 0x101, K =< 0x137, K mod 2 =:= 1, K =\= 0x131 -> U is K - 1
    ;   K >= 0x13A, K =< 0x148, K mod 2 =:= 0 -> U is K - 1
    ;   K >= 0x14B, K =< 0x177, K mod 2 =:= 1 -> U is K - 1
    ;   K >= 0x17A, K =< 0x17E, K mod 2 =:= 0 -> U is K - 1
    ;   K >= 0x430, K =< 0x44F -> U is K - 32
    ;   K >= 0x450, K =< 0x45F -> U is K - 80
    ;   K =:= 0x491 -> U = 0x490
    ;   U = K
    ).
mx_lower([], []).
mx_lower([C|Cs], [L|Ls]) :- mx_lower_char(C, L), mx_lower(Cs, Ls).

mx_byte_len([], 0).
mx_byte_len([C|Cs], N) :-
    char_code(C, K), ( K < 0x80 -> L = 1 ; K < 0x800 -> L = 2 ; K < 0x10000 -> L = 3 ; L = 4 ),
    mx_byte_len(Cs, N0), N is N0 + L.

% ---------------------------------------------------------------------------
% Tokens: t(Type, Chars, ByteStart, ByteStop), Type = w | n | s | p
% Words keep inner apostrophes and hyphens ("п'ять", "don't", "Coca-Cola").
% ---------------------------------------------------------------------------

mx_tokens(Cs, Toks) :- mx_toks(Cs, 0, Toks).
mx_toks([], _, []).
mx_toks([C|Cs], B, [t(T, [C|W], B, E)|Ts]) :-
    (   mx_letter(C) -> T = w, mx_word_body(Cs, W, Rest)
    ;   mx_digit(C) -> T = n, mx_run(mx_digit, Cs, W0, Rest0), mx_num_suffix(Rest0, W0, W, Rest)
    ;   mx_space(C) -> T = s, mx_run(mx_space, Cs, W, Rest)
    ;   T = p, W = [], Rest = Cs
    ),
    mx_byte_len([C|W], L), E is B + L,
    mx_toks(Rest, E, Ts).
%  "10'da", "2024'te": a Turkish suffix after an apostrophe stays with the number.
mx_num_suffix([A, L|Cs], W0, W, Rest) :- mx_apos(A), mx_letter(L), !,
    mx_run(mx_letter, [L|Cs], S, Rest), append(W0, [A|S], W).
mx_num_suffix(Rest, W, W, Rest).
mx_word_body([C|Cs], [C|W], Rest) :- mx_letter(C), !, mx_word_body(Cs, W, Rest).
mx_word_body([A, C|Cs], [A, C|W], Rest) :- ( mx_apos(A) ; A == ('-') ), mx_letter(C), !, mx_word_body(Cs, W, Rest).
mx_word_body(Cs, [], Cs).
mx_run(P, [C|Cs], [C|W], Rest) :- call(P, C), !, mx_run(P, Cs, W, Rest).
mx_run(_, Cs, [], Cs).

% ---------------------------------------------------------------------------
% Evidence: mx_evidence(+Lang, +Lower, +Word, -Score)
% ---------------------------------------------------------------------------

mx_script(W, S) :- mx_count(W, 0, 0, Cy, La), ( Cy > La -> S = cyr ; La > 0 -> S = lat ; S = other ).
mx_count([], Cy, La, Cy, La).
mx_count([C|Cs], Cy0, La0, Cy, La) :-
    ( mx_cyr(C) -> Cy1 is Cy0 + 1, La1 = La0 ; mx_lat(C) -> La1 is La0 + 1, Cy1 = Cy0 ; Cy1 = Cy0, La1 = La0 ),
    mx_count(Cs, Cy1, La1, Cy, La).

mx_lang_script(uk, cyr). mx_lang_script(ru, cyr).
mx_lang_script(tr, lat). mx_lang_script(en, lat). mx_lang_script(pl, lat).

mx_evidence(L, Lw, W, S) :-
    ( mx_sw(L, Lw) -> S1 = 3 ; mx_sw2(L, Lw) -> S1 = 5 ; mx_num_ev(L, Lw) -> S1 = 5 ; S1 = 0 ),
    mx_letters_score(L, Lw, S2),
    mx_shape_score(L, Lw, W, S3),
    mx_capital_i(L, W, S4),
    S is S1 + S2 + S3 + S4.

%  Words that the next word decides: Turkish "on" (ten) before a unit
%  ("on beş"), English "on" before "the".
mx_bigram(tr, "on", N, 6) :- memberchk(N, ["bir", "iki", "üç", "dört", "beş", "altı", "yedi", "sekiz", "dokuz", "bin", "milyon",
    "birinci", "ikinci", "üçüncü", "dördüncü", "beşinci", "altıncı", "yedinci", "sekizinci", "dokuzuncu",
    "ocak", "şubat", "mart", "nisan", "mayıs", "haziran", "temmuz", "ağustos", "eylül", "ekim", "kasım", "aralık"]), !.
mx_bigram(en, "on", N, 3) :- memberchk(N, ["the", "a", "an", "my", "your", "his", "her", "our", "their", "this", "that", "monday",
    "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "time", "top"]), !.
mx_bigram(en, "up", "to", 6) :- !.                       % "to" is also Polish
mx_bigram(_, _, _, 0).

%  Number words (mx_numw/2, generated from each library's own TN output):
%  a word that only one language spells this way is evidence for it.
mx_num_langs(Lw, Ls) :- mx_apos(Lw, Lw1), ( append(P, [('-')|_], Lw1), P \== [] -> true ; P = Lw1 ),
    atom_chars(A, P), mx_numw(A, Ls), !.                       % "ноль-ноль": by its first part
mx_num_langs(_, []).
mx_num_ev(L, Lw) :- mx_num_langs(Lw, [L]), \+ memberchk(Lw, ["bin", "on", "oh"]).     % also English words
%  A number word that several languages spell alike ("шести", "сорока") is
%  equal evidence for each of them: ending rules do not apply to it.
mx_num_even(NLs, Es0, Es) :- NLs = [_, _|_],
    findall(L-E, ( member(L-E, Es0), memberchk(L, NLs) ), Vs), Vs \== [], !, mx_max_val(Vs, M),
    findall(L-E1, ( member(L-E, Es0), ( memberchk(L, NLs) -> E1 = M ; E1 = E ) ), Es).
mx_num_even(_, Es, Es).
mx_apos([], []).
mx_apos([C|Cs], [D|Ds]) :- ( memberchk(C, "’ʼ`") -> D = '\'' ; D = C ), mx_apos(Cs, Ds).

mx_has(W, Cs) :- member(C, W), memberchk(C, Cs), !.
mx_has_sub(W, Sub) :- append(_, T, W), append(Sub, _, T), !.
mx_ends(W, Es) :- member(E, Es), append(_, E, W), !.

mx_letters_score(uk, W, S) :- ( mx_has(W, "іїєґ") -> S = 6 ; S = 0 ).
mx_letters_score(ru, W, S) :- ( mx_has(W, "ыэъё") -> S = 6 ; S = 0 ).
mx_letters_score(pl, W, S) :- ( mx_has(W, "ąęłńśźżć") -> S = 6 ; mx_has(W, "ó") -> S = 4 ; S = 0 ).
mx_letters_score(tr, W, S) :- ( mx_has(W, "ğış") -> S = 6 ; mx_has(W, "çöü") -> S = 5 ; S = 0 ).
mx_letters_score(en, W, S) :- ( mx_has(W, "qx") -> S = 2 ; S = 0 ).
%  "I" (capital, alone) is English.
mx_capital_i(en, ['I'], 3) :- !.
mx_capital_i(_, _, 0).

mx_shape_score(uk, W, Orig, S) :-
    ( member(A, Orig), mx_apos(A) -> S1 = 4 ; S1 = 0 ),
    ( mx_ends(W, ["цять", "ння", "ою", "ої", "ії", "ію", "ією", "ів", "ці", "ться"]) -> S2 = 1 ; S2 = 0 ),
    ( mx_has_sub(W, "цят") -> S3 = 3 ; S3 = 0 ),
    ( W = [_, _, _|_], mx_ends(W, ["ав", "ив", "ів", "яв", "ала", "ила", "ти"]) -> S4 = 1 ; S4 = 0 ),
    ( mx_ends(W, ["лося", "лася", "лися", "ється", "ються", "иться", "ться"]), \+ mx_ends(W, ["ется", "ится", "ются", "ятся"]) -> S5 = 2 ; S5 = 0 ),
    ( mx_has_sub(W, "ьо") -> S6 = 2 ; S6 = 0 ),
    S is S1 + S2 + S3 + S4 + S5 + S6.
mx_shape_score(ru, W, _, S) :-
    ( mx_ends(W, ["цать", "ый", "ая", "ое", "ые", "ие", "ия", "ию", "ние", "ого", "ов", "ться"]) -> S1 = 1 ; S1 = 0 ),
    ( mx_ends(W, ["ая", "ое", "ые"]) -> S2a = 2 ; S2a = 0 ),
    ( mx_has_sub(W, "цат") -> S2b = 3 ; S2b = 0 ),
    ( member(P, ["пят", "девят", "девян", "седьм", "четыр", "четвёрт", "восем", "восьмид", "кило", "миллион", "миллиард",
                 "процент"]), append(P, _, W) -> S2c = 3 ; S2c = 0 ),
    S2 is S2a + S2b + S2c,
    ( W = [_, _, _|_], mx_ends(W, ["ал", "ил", "ел", "ял", "ть", "ешь", "ишь"]) -> S3 = 1 ; S3 = 0 ),
    ( mx_ends(W, ["лось", "лась", "лись", "ется", "ается", "ится", "ются", "ятся", "утся", "атся"]) -> S4 = 2 ; S4 = 0 ),
    ( W = [_, _, _, _|_], mx_ends(W, ["ов", "ев"]) -> S5 = 2 ; S5 = 0 ),
    ( W = [_, _, _|_], mx_ends(W, ["ия", "ие", "ии", "ию", "ией"]) -> S7 = 3 ; S7 = 0 ),
    ( W = [_, _, _, _, _|_], mx_ends(W, ["том", "ьом", "ром", "ном", "дом", "мом"]), \+ mx_ends(W, ["ому"]) -> S8 = 1 ; S8 = 0 ),
    ( W = ['и', _|_] -> S6 = 2 ; W = ['е', _|_] -> S6 = 1 ; S6 = 0 ),
    S is S1 + S2 + S3 + S4 + S5 + S6 + S7 + S8.
mx_shape_score(pl, W, _, S) :-
    ( ( mx_has_sub(W, "sz") ; mx_has_sub(W, "cz") ; mx_has_sub(W, "rz") ) -> S1 = 2 ; S1 = 0 ),
    ( mx_ends(W, ["ów", "ych", "ego", "emu", "ami", "ach", "ość", "ski", "cki", "ać", "ić", "eć", "ie", "ny", "na", "wy"]) -> S2 = 1 ; S2 = 0 ),
    ( mx_has(W, "w") -> S3 = 1 ; S3 = 0 ),
    ( W = [_, _, _|_], mx_ends(W, ["ło", "ła", "ły", "ano", "ono", "em", "ią", "ię", "cie", "dzie"]) -> S4 = 1 ; S4 = 0 ),
    S is S1 + S2 + S3 + S4.
mx_shape_score(tr, W, _, S) :-
    ( ( mx_has_sub(W, "yor") ; mx_ends(W, ["mak", "mek", "ımız", "imiz", "umuz", "ümüz", "sınız", "siniz"]) ) -> S0 = 3 ; S0 = 0 ),
    ( mx_ends(W, ["lar", "ler", "yor", "nın", "nin", "nun", "nün", "dır", "dir", "dur", "dür", "mış", "miş", "sın", "sin",
                  "ını", "ini", "ında", "inde", "dan", "den", "tan", "ten", "lık", "lik", "cı", "ci", "acak", "ecek",
                  "dı", "di", "du", "dü", "tı", "ti", "tu", "tü", "miş", "muş", "müş"]) -> S1 = 2 ; S1 = 0 ),
    ( mx_has(W, "v") -> S2 = 1 ; S2 = 0 ),
    S is S0 + S1 + S2.
mx_shape_score(en, W, _, S) :-
    ( ( mx_has_sub(W, "th") ; mx_has_sub(W, "wh") ; mx_has_sub(W, "ck") ; mx_has_sub(W, "sh") ; mx_has_sub(W, "ee") ;
        mx_has_sub(W, "oo") ; mx_has_sub(W, "ou") ; mx_has_sub(W, "ea") ) -> S1 = 2 ; S1 = 0 ),
    ( mx_ends(W, ["ing", "tion", "ly", "ed", "ness", "ment", "ful", "ous", "able"]) -> S2 = 2 ; S2 = 0 ),
    ( mx_has(W, "wv") -> S3 = 1 ; S3 = 0 ),
    S is S1 + S2 + S3.

% ---------------------------------------------------------------------------
% Costs and the best labelling
% ---------------------------------------------------------------------------

%  mx_costs(+Opts, +Langs, +Word, -Costs, -Evidence): Costs = [L-C, ...] in Langs order.
mx_costs(O, Langs, W, Costs, Ev) :- mx_costs(O, Langs, W, none, Costs, Ev).
mx_costs(O, Langs, W, Next, Costs, Ev) :-
    mx_script(W, Sc), mx_lower(W, Lw),
    (   Sc == other -> mx_zero(Langs, Costs), Ev = none
    ;   findall(L-E, ( member(L, Langs), mx_lang_script(L, Sc), mx_evidence(L, Lw, W, E0), mx_bigram(L, Lw, Next, B), E is E0 + B ), Es1),
        mx_num_langs(Lw, NLs), mx_num_even(NLs, Es1, Es),
        ( Es == [] -> Max = 0 ; mx_max_val(Es, Max) ),
        mx_opt(O, foreign_words, FW), mx_opt(O, default_language, D),
        findall(L-C, ( member(L, Langs), mx_cost1(L, Sc, Es, Max, FW, D, C) ), Costs),
        mx_word_ev(Costs, Ev)
    ).
%  Costs are tenths: evidence differences (capped at 10) times ten, a script
%  mismatch 300 (30 with foreign_words=host), and 1 for a language other than
%  the default (which breaks ties toward it).
mx_cost1(L, Sc, Es, Max, FW, D, C) :-
    (   memberchk(L-E, Es) -> C0 is Max - E, ( C0 > 10 -> C1 = 100 ; C1 is C0 * 10 )
    ;   Sc == lat, mx_lang_script(L, cyr), FW == host -> C1 = 30
    ;   C1 = 300
    ),
    ( L == D -> C = C1 ; C is C1 + 1 ).
mx_zero([], []).
mx_zero([L|Ls], [L-0|Cs]) :- mx_zero(Ls, Cs).
mx_max_val([_-V|T], M) :- mx_max_val_(T, V, M).
mx_max_val_([], M, M).
mx_max_val_([_-V|T], A, M) :- ( V > A -> A1 = V ; A1 = A ), mx_max_val_(T, A1, M).
%  The language with a strictly lowest cost, or none.
mx_word_ev(Costs, Ev) :-
    Costs = [L0-C0|T], mx_min_pair(T, L0-C0, L-C),
    ( member(L2-C2, Costs), L2 \== L, C2 =< C + 1 -> Ev = none ; Ev = L ).
mx_min_pair([], P, P).
mx_min_pair([L-C|T], L0-C0, P) :- ( C < C0 -> mx_min_pair(T, L-C, P) ; mx_min_pair(T, L0-C0, P) ).

%  Viterbi over the words: items wi(Costs, BreakBefore, NumberLangs). A switch
%  between two words that can be one number in some language costs 30 more;
%  one right after a number word costs 5 more, so on a near tie the number goes
%  with the word after it ("до сорока шести километров").
mx_viterbi(Langs, Default, [wi(C1, _, N1)|Items], Labels) :-
    findall(L-v(V, [L]), ( member(L, Langs), memberchk(L-E, C1), ( L == Default -> P = 0 ; P = 10 ), V is E + P ), S0),
    mx_vsteps(Items, Langs, N1, S0, S),
    S = [F|Rest], mx_vbest(Rest, F, _-v(_, RevPath)),
    reverse(RevPath, Labels).
mx_vsteps([], _, _, S, S).
mx_vsteps([wi(Cs, Br, NL)|Items], Langs, PNL, S0, S) :-
    ( Br == true -> Sw0 = 10 ; Br == clause -> Sw0 = 25 ; Sw0 = 40 ),
    findall(L-v(V, [L|P]), ( member(L, Langs), memberchk(L-E, Cs),
                             ( Br \== false -> Sw = Sw0
                             ; member(X, NL), memberchk(X, PNL) -> Sw is Sw0 + 30
                             ; NL == [], PNL \== [] -> Sw is Sw0 + 5        % a number goes with the next word
                             ; Sw = Sw0 ),
                             mx_vprev(S0, L, Sw, V0, P), V is V0 + E ), S1),
    mx_vsteps(Items, Langs, NL, S1, S).
%  The best previous state for L: a switch wins ties, so switches come as
%  late as possible (words with no evidence stay with the language before).
mx_vprev(S0, L, Sw, V, P) :-
    memberchk(L-v(VS, PS), S0),
    findall(V1-P1, ( member(L1-v(V0, P1), S0), L1 \== L, V1 is V0 + Sw ), Others),
    mx_vpick(Others, VS-PS, V-P).
mx_vpick([], B, B).
mx_vpick([V-P|T], BV-BP, B) :- ( V =< BV -> mx_vpick(T, V-P, B) ; mx_vpick(T, BV-BP, B) ).
mx_vbest([], B, B).
mx_vbest([L-v(V, P)|T], BL-v(BV, BP), B) :- ( V < BV -> mx_vbest(T, L-v(V, P), B) ; mx_vbest(T, BL-v(BV, BP), B) ).

% ---------------------------------------------------------------------------
% Segments
% ---------------------------------------------------------------------------

mx_segments(O, Cs, Pieces) :-
    mx_opt(O, languages, Langs0), mx_known(Langs0, Langs), Langs \== [],
    mx_opt(O, default_language, D0), ( memberchk(D0, Langs) -> D = D0 ; Langs = [D|_] ),
    mx_tokens(Cs, Toks),
    mx_word_items(Toks, O, Langs, false, Items),
    (   \+ memberchk(word(_, _, _), Items) -> maplist(mx_label_all(D), Toks, Labeled)
    ;   mx_items_only(Items, WIs), mx_viterbi(Langs, D, WIs, Labels),
        mx_attach(Items, Labels, LToks),
        mx_label_gaps(LToks, Labeled)
    ),
    mx_runs(Labeled, Runs0),
    ( memberchk(en, Langs) -> mx_latin_en(Runs0, Runs1), mx_join_runs(Runs1, Runs) ; Runs = Runs0 ),
    mx_pieces(Runs, Pieces).

%  A Latin stretch with no evidence of its own ("iPhone", "Warsaw") is English.
mx_latin_en([], []).
mx_latin_en([run(L, Ts, false)|Rs], [run(L1, Ts, false)|Out]) :- !,
    ( mx_lang_script(L, lat), mx_run_script(Ts, lat), mx_run_words(Ts, N), N =< 2 -> L1 = en ; L1 = L ), mx_latin_en(Rs, Out).
mx_latin_en([R|Rs], [R|Out]) :- mx_latin_en(Rs, Out).
mx_run_words(Ts, N) :- findall(x, member(t(w, _, _, _), Ts), Xs), length(Xs, N).
mx_run_script(Ts, S) :- member(t(w, W, _, _), Ts), mx_script(W, S), !.
mx_join_runs([run(L, T1, E1), run(L, T2, E2)|Rs], Out) :- !,
    append(T1, T2, T), ( E1 == true -> E = true ; E = E2 ), mx_join_runs([run(L, T, E)|Rs], Out).
mx_join_runs([R|Rs], [R|Out]) :- !, mx_join_runs(Rs, Out).
mx_join_runs([], []).

mx_known([], []).
mx_known([L|Ls], Out) :- ( mx_lang_script(L, _) -> Out = [L|O1] ; Out = O1 ), mx_known(Ls, O1).

mx_unit_word(W) :- memberchk(W, ["km", "m", "cm", "mm", "kg", "g", "mg", "t", "l", "ml", "h", "min", "s", "ms", "GB",
    "MB", "KB", "kB", "TB", "kW", "W", "MW", "V", "Hz", "kHz", "MHz", "GHz", "dB", "ha", "kWh", "mAh", "kcal", "dpi",
    "px", "fps", "rpm", "ppm", "mph", "lb", "lbs", "oz", "ft", "Mb", "Gb", "Mbps", "Gbps"]).
%  Items: word(Tok, wi(Costs, Break, NumberLangs), Ev) or other(Tok); Break: a sentence end since the last word.
mx_word_items(Toks, O, Langs, Br, Items) :- mx_wi(Toks, none, O, Langs, Br, Items).
%  mx_wi(Tokens, PrevNonSpaceToken, ...)
mx_wi([], _, _, _, _, []).
mx_wi([T|Ts], Prev, O, Langs, Br, [I|Is]) :-
    T = t(Ty, W, _, _),
    (   Ty == w, \+ mx_neutral_word(W, Prev), \+ mx_glued_to_digits(T, Prev, Ts)
    ->  ( Ts = [t(s, _, _, _), t(w, NW, _, _)|_] -> mx_lower(NW, NL) ; NL = none ),
        mx_costs(O, Langs, W, NL, Costs, Ev), mx_lower(W, Lw), mx_num_langs(Lw, NLs),
        I = word(T, wi(Costs, Br, NLs), Ev), Br1 = false
    ;   I = other(T),
        (   mx_break_tok(T), mx_break_next(Ts), \+ mx_ordinal_dot(T, Prev, Ts) -> Br1 = true
        ;   Br \== true, T = t(p, [C], _, _), memberchk(C, ",;:—–()") -> Br1 = clause
        ;   Br1 = Br
        )
    ),
    ( Ty == s -> Prev1 = Prev ; Prev1 = T ),
    mx_wi(Ts, Prev1, O, Langs, Br1, Is).

%  Words that belong to no language: Roman numerals ("XXI", "III"), and after a
%  number units ("5 kg", "65 m/s²") and codes ("100 USD", "50 TL", "12 млрд USD").
mx_neutral_word(W, _) :- W = [_, _|_], mx_roman_chars(W), !.
mx_neutral_word(W, _) :- W = [_, _|_], length(W, L), L =< 5, mx_all_upper_lat(W), !.          % "ISBN", "NATO", "IT"
mx_neutral_word([C], t(p, ['°'], _, _)) :- memberchk(C, "CFK"), !.
mx_neutral_word(W, Prev) :-
    (   Prev = t(n, _, _, _) -> true
    ;   Prev = t(p, [C], _, _), memberchk(C, "/°²³µ")
    ;   Prev = t(w, PW, _, _), ( mx_unit_word(PW) -> true ; mx_lower(PW, PL), memberchk(PL, ["млн", "млрд", "трлн", "тыс", "тис",
            "mln", "mld", "tys", "bln", "mn", "bn", "m", "k", "milyon", "milyar", "bin"]) )
    ),
    ( mx_unit_word(W) -> true
    ; mx_lower(W, Lw), memberchk(Lw, ["mln", "mld", "bln", "tys", "млн", "млрд", "трлн", "тыс", "тис"]) -> true
    ; W = [_|_], length(W, L), L =< 4, mx_all_upper_lat(W) ), !.
%  Short Latin words glued to digits: "IPv6", "2G", "v6", "x86".
mx_glued_to_digits(t(_, W, B, E), Prev, Ts) :-
    W = [C|_], mx_lat(C), length(W, L), L =< 4,
    ( Prev = t(n, _, _, B) ; Ts = [t(n, _, E, _)|_] ), !.
mx_roman_chars([]).
mx_roman_chars([C|Cs]) :- memberchk(C, "IVXLCDM"), mx_roman_chars(Cs).
mx_all_upper_lat([]).
mx_all_upper_lat([C|Cs]) :- char_code(C, K), K >= 0'A, K =< 0'Z, mx_all_upper_lat(Cs).

mx_break_tok(t(p, [C], _, _)) :- memberchk(C, ".!?…").
mx_break_tok(t(s, W, _, _)) :- memberchk('\n', W).
%  A full stop ends a sentence only before a space or the end ("05.06.2024" does not).
mx_break_next([]).
mx_break_next([t(s, _, _, _)|R]) :- \+ ( R = [t(p, [D], _, _)|_], memberchk(D, "—–-,") ).
mx_break_next([t(p, [C], _, _)|_]) :- memberchk(C, ".!?…\"”»)’'").
mx_break_in(Gap, NextWord, I) :-
    nth0(I, Gap, T), mx_break_tok(T), I1 is I + 1, length(Gap, N), ( I1 >= N -> true ; nth0(I1, Gap, Nx), mx_break_next([Nx]) ),
    \+ ( I2 is I + 2, nth0(I2, Gap, t(p, [D], _, _)), memberchk(D, "—–-,") ),
    \+ ( T = t(p, [('.')], _, _), I0 is I - 1, I0 >= 0, nth0(I0, Gap, t(n, _, _, _)), I + 2 >= N, mx_lower_word(NextWord) ).
mx_ordinal_dot(t(p, [('.')], _, _), t(n, _, _, _), [t(s, _, _, _), W|_]) :- mx_lower_word(W).
%  "18. katta", "3. piętrze": a dot after a number before a lowercase word is an ordinal's, not a sentence end.
mx_lower_word(t(w, [C|_], _, _)) :- mx_lower_char(C, C), \+ mx_upper_char(C, C).
mx_items_only([], []).
mx_items_only([word(_, WI, _)|T], [WI|R]) :- !, mx_items_only(T, R).
mx_items_only([_|T], R) :- mx_items_only(T, R).

%  Labels onto the word items: lt(Label, Tok, Ev) for words, n(Tok) for the rest.
mx_attach([], _, []).
mx_attach([word(T, _, Ev)|Is], [L|Ls], [lt(L, T, E)|Out]) :- !, ( Ev == L -> E = true ; E = false ), mx_attach(Is, Ls, Out).
mx_attach([other(T)|Is], Ls, [n(T)|Out]) :- mx_attach(Is, Ls, Out).

mx_label_all(D, T, lt(D, T, false)).

%  Neutral tokens take a side: before the first word the first word's
%  language, after the last word the last word's, between two words of one
%  language that language; between two languages see mx_split.
mx_label_gaps(LToks, Out) :- mx_lg(LToks, none, Out).
mx_lg([], _, []).
mx_lg([lt(L, T, E)|R], _, [lt(L, T, E)|Out]) :- !, mx_lg(R, L, Out).
mx_lg(R0, Prev, Out) :-
    mx_take_neutral(R0, Gap, R1),
    (   R1 = [lt(Next, _, _)|_] -> true ; Next = none ),
    (   Prev == none, Next == none -> fail
    ;   Prev == none -> mx_all(Gap, Next, G1)
    ;   Next == none -> mx_all(Gap, Prev, G1)
    ;   Prev == Next -> mx_all(Gap, Prev, G1)
    ;   R1 = [lt(_, NT, _)|_], mx_split(Gap, NT, K), length(A, K), append(A, B, Gap), mx_all(A, Prev, GA), mx_all(B, Next, GB), append(GA, GB, G1)
    ),
    append(G1, Out1, Out), mx_lg(R1, Prev, Out1).
mx_take_neutral([n(T)|R], [T|G], R1) :- !, mx_take_neutral(R, G, R1).
mx_take_neutral(R, [], R).
mx_all([], _, []).
mx_all([T|Ts], L, [lt(L, T, false)|Out]) :- mx_all(Ts, L, Out).

%  mx_split(+Gap, -K): the first K tokens go with the word before.
mx_split(Gap, NextWord, K) :-
    (   findall(I0, mx_break_in(Gap, NextWord, I0), Is), Is \== [] -> last(Is, I), K0 is I + 1, mx_skip_closers(Gap, K0, K)
    ;   mx_first_index(Gap, mx_numeric_tok, D)
    ->  (   mx_clause_after(Gap, D, P) -> K is P + 1
        ;   D > 0, D1 is D - 1, nth0(D1, Gap, t(p, [S], _, _)), memberchk(S, "$€£₴₽¥+-−№#~≈") -> K = D1
        ;   K = D
        )
    ;   findall(J, mx_left_at(Gap, J), Js), Js \== [] -> last(Js, I), K is I + 1
    ;   K = 0
    ).
mx_numeric_tok(t(n, _, _, _)).
mx_num_tok(t(n, _, _, _)).
mx_clause_tok(t(p, [C], _, _)) :- memberchk(C, ",;:)]»”—–").
mx_left_tok(t(p, [C], _, _)) :- \+ memberchk(C, "(«„“\"[").
%  Punctuation goes with the word before, unless it opens or is glued to the next word ("`code`", "(see").
mx_left_at(Gap, I) :- nth0(I, Gap, T), mx_left_tok(T), I1 is I + 1, length(Gap, N), ( I1 >= N -> T \= t(p, ['`'], _, _), T \= t(p, ['\''], _, _) ; nth0(I1, Gap, t(s, _, _, _)) ; nth0(I1, Gap, t(p, _, _, _)) ).
mx_skip_closers(Gap, K0, K) :-
    ( nth0(K0, Gap, t(p, [C], _, _)), memberchk(C, ")]»”\"'’") -> K1 is K0 + 1, mx_skip_closers(Gap, K1, K) ; K = K0 ).
mx_first_index(L, P, I) :- nth0(I, L, X), call(P, X), !.
mx_last_index(L, P, I) :- findall(J, ( nth0(J, L, X), call(P, X) ), Js), Js \== [], last(Js, I).
mx_after_index(L, From, P, I) :- nth0(I, L, X), I > From, call(P, X), !.
%  The first clause punctuation after token From that ends a phrase (a space or the end follows).
mx_clause_after(Gap, From, I) :-
    length(Gap, N),
    findall(J, ( nth0(J, Gap, X), J > From, mx_clause_tok(X), J1 is J + 1, ( J1 >= N -> true ; nth0(J1, Gap, t(s, _, _, _)) ) ), Js),
    Js \== [], last(Js, I).

%  Runs of one label, then the spaces at their edges become gaps.
mx_runs([], []).
mx_runs([lt(L, T, E)|R], [run(L, [T|Ts], Ev)|Runs]) :-
    mx_same(R, L, Ts, E, Ev, R1), mx_runs(R1, Runs).
mx_same([lt(L, T, E)|R], L, [T|Ts], E0, Ev, R1) :- !, ( E == true -> E1 = true ; E1 = E0 ), mx_same(R, L, Ts, E1, Ev, R1).
mx_same(R, _, [], Ev, Ev, R).

mx_pieces([], []).
mx_pieces([run(L, Ts, Ev)|Rs], Pieces) :-
    mx_lead_spaces(Ts, Lead, Ts1), reverse(Ts1, RT), mx_lead_spaces(RT, TrailR, RMid), reverse(RMid, Mid), reverse(TrailR, Trail),
    mx_gap_piece(Lead, P1), mx_seg_piece(L, Mid, Ev, P2), mx_gap_piece(Trail, P3),
    append([P1, P2, P3], P), mx_pieces(Rs, Ps1), append(P, Ps1, Pieces0), mx_merge_gaps(Pieces0, Pieces).
mx_lead_spaces([T|Ts], [T|S], R) :- T = t(s, _, _, _), !, mx_lead_spaces(Ts, S, R).
mx_lead_spaces(Ts, [], Ts).
mx_gap_piece([], []) :- !.
mx_gap_piece(Ts, [gap(B, E, Cs)]) :- mx_span(Ts, B, E, Cs).
mx_seg_piece(_, [], _, []) :- !.
mx_seg_piece(L, Ts, Ev, [seg(L, B, E, Cs, Ev)]) :- mx_span(Ts, B, E, Cs).
mx_span(Ts, B, E, Cs) :- Ts = [t(_, _, B, _)|_], last(Ts, t(_, _, _, E)), mx_chars(Ts, Cs).
mx_chars([], []).
mx_chars([t(_, C, _, _)|Ts], Cs) :- mx_chars(Ts, C1), append(C, C1, Cs).
mx_merge_gaps([gap(B, _, C1), gap(_, E, C2)|R], Out) :- !, append(C1, C2, C), mx_merge_gaps([gap(B, E, C)|R], Out).
mx_merge_gaps([P|R], [P|Out]) :- !, mx_merge_gaps(R, Out).
mx_merge_gaps([], []).

%  The pieces as text for the Rust side: one record per piece, fields
%  Kind Lang Start Stop Evidence Text separated by U+001F, records by U+001E.
mx_segments_text(O, Cs, Out) :- mx_segments(O, Cs, Ps), mx_encode(Ps, Out).
mx_encode([], []).
mx_encode([P|Ps], Out) :-
    (   P = seg(L, B, E, Cs, Ev) -> K = s, atom_chars(L, LC), ( Ev == true -> EC = t ; EC = f )
    ;   P = gap(B, E, Cs), K = g, LC = "-", EC = f
    ),
    number_chars(B, BC), number_chars(E, ECs),
    F = '\x1f\',
    append([[K, F], LC, [F], BC, [F], ECs, [F, EC, F], Cs, ['\x1e\']], R),
    mx_encode(Ps, Out1), append(R, Out1, Out).

% ---------------------------------------------------------------------------
% ASR helpers: fillers and punctuation for the whole text
% ---------------------------------------------------------------------------

mx_filler(W) :- memberchk(W, ["uh", "um", "uhm", "umm", "er", "erm", "hmm", "hm", "mm", "mmm", "ah",
    "yyy", "yy", "yyyy", "eee", "ee", "eeee", "ehm", "ııı", "ıı", "ıııı", "е", "ее", "е-е", "м-м", "мм", "ммм",
    "хм", "э", "ээ", "эээ", "э-э", "эм", "эмм", "хмм", "а-а", "ааа"]), !.

%  Removes hesitation words (of every language) and the spaces after them.
mx_drop_fillers(Cs, Out) :- mx_tokens(Cs, Ts), mx_df(Ts, Kept), mx_chars(Kept, Out0), mx_trim(Out0, Out).
mx_df([], []).
mx_df([t(w, W, _, _)|Ts], Out) :- mx_lower(W, L), mx_filler(L), !,
    ( Ts = [t(p, [','], _, _)|Ts1] -> true ; Ts1 = Ts ),
    ( Ts1 = [t(s, _, _, _)|Ts2] -> true ; Ts2 = Ts1 ), mx_df(Ts2, Out).
mx_df([T|Ts], [T|Out]) :- mx_df(Ts, Out).
mx_trim(Cs, T) :- mx_drop_sp(Cs, C1), reverse(C1, R1), mx_drop_sp(R1, R2), reverse(R2, T).
mx_drop_sp([C|Cs], R) :- mx_space(C), !, mx_drop_sp(Cs, R).
mx_drop_sp(Cs, Cs).

%  Capital first letter and a final "." or "?" (question words of Lang).
mx_punctuate(Lang, Cs, Out) :-
    mx_tokens(Cs, Ts0), mx_norm_spaces(Ts0, Ts), mx_chars(Ts, C1), mx_trim(C1, C2),
    (   C2 == [] -> Out = []
    ;   C2 = [F|R], mx_upper_char(F, U), last(C2, Last),
        findall(Lw, ( member(t(w, W, _, _), Ts), mx_lower(W, Lw) ), Ws),
        (   memberchk(Last, ".!?…") -> End = []
        ;   mx_question(Lang, Ws) -> End = "?"
        ;   End = "."
        ),
        append([U|R], End, Out)
    ).
mx_norm_spaces([], []).
mx_norm_spaces([t(s, _, B, E)|Ts], [t(s, " ", B, E)|Out]) :- !, mx_norm_spaces(Ts, Out).
mx_norm_spaces([T|Ts], [T|Out]) :- mx_norm_spaces(Ts, Out).

mx_question(uk, [F|Ws]) :- ( memberchk(F, ["чи", "хто", "що", "де", "коли", "чому", "навіщо", "як", "скільки", "куди", "звідки",
    "який", "яка", "яке", "які", "чий", "чия", "чиє", "чиї", "кого", "кому", "ким", "чого", "чим"]) -> true ; memberchk("чи", Ws) ).
mx_question(ru, [F|Ws]) :- ( memberchk(F, ["разве", "неужели", "кто", "что", "где", "когда", "почему", "зачем", "как", "сколько",
    "куда", "откуда", "чей", "чья", "чьё", "чье", "чьи", "какой", "какая", "какое", "какие", "который", "кого", "кому",
    "кем", "чем", "чего"]) -> true ; memberchk("ли", Ws) ).
mx_question(en, [F|_]) :- memberchk(F, ["what", "who", "whom", "whose", "where", "when", "why", "how", "which", "is", "are",
    "was", "were", "do", "does", "did", "can", "could", "will", "would", "should", "shall", "may", "might", "have", "has",
    "had", "am", "isn't", "aren't", "don't", "doesn't", "didn't", "can't", "won't"]).
mx_question(pl, [F|_]) :- memberchk(F, ["czy", "kto", "co", "gdzie", "kiedy", "dlaczego", "czemu", "jak", "ile", "dokąd",
    "skąd", "który", "która", "które", "jaki", "jaka", "jakie", "czyj", "czyja", "czyje", "kogo", "komu", "kim", "czego", "czym"]).
mx_question(tr, [F|Ws]) :-
    (   memberchk(F, ["ne", "neden", "niçin", "niye", "nasıl", "nerede", "nereye", "nereden", "kim", "kimi", "kime", "hangi",
            "kaç", "ne zaman", "nedir", "kimdir"]) -> true
    ;   member(W, [F|Ws]), mx_tr_particle(W)
    ).
mx_tr_particle(W) :- member(P, ["mi", "mı", "mu", "mü"]), append(P, _, W), length(W, L), L =< 6, !.

% ---------------------------------------------------------------------------
% A language-neutral tokenizer and sentence splitter
% ---------------------------------------------------------------------------

mx_tokenize_subs(Cs, Subs) :- mx_tokens(Cs, Ts), findall(sub(B, E, W), ( member(t(Ty, W, B, E), Ts), Ty \== s ), Subs).

%  Sentences end at . ! ? … (and closing quotes) before a space and a capital
%  letter, a digit or an opening quote; not after a single capital letter or
%  a short lowercase abbreviation ("np.", "т.е.", "e.g.").
mx_sentence_subs(Cs, Subs) :- mx_tokens(Cs, Ts), mx_sent(Ts, [], Subs).
mx_sent([], Cur, Subs) :- mx_flush(Cur, Subs, []).
mx_sent([T|Ts], Cur, Subs) :-
    (   mx_break_tok(T), T = t(p, _, _, _), \+ mx_no_break(Cur), mx_closers(Ts, Cl, Rest), mx_next_starts(Rest)
    ->  append([T|Cl], [], E), reverse(E, ER), append(ER, Cur, Cur1), mx_flush(Cur1, Subs, Subs1), mx_sent(Rest, [], Subs1)
    ;   mx_sent(Ts, [T|Cur], Subs)
    ).
mx_closers([T|Ts], [T|Cl], R) :- T = t(p, [C], _, _), memberchk(C, ".!?…\"”»)’'"), !, mx_closers(Ts, Cl, R).
mx_closers(Ts, [], Ts).
mx_next_starts([]).
mx_next_starts([t(s, _, _, _)|R]) :- mx_skip_s(R, R1),
    ( R1 = [] -> true ; R1 = [t(w, [C|_], _, _)|_] -> mx_upper_char(C, C), \+ mx_lower_char(C, C) ; R1 = [t(n, _, _, _)|_] -> true
    ; R1 = [t(p, [C], _, _)|_], memberchk(C, "\"„“«(-–—") ).
mx_skip_s([t(s, _, _, _)|R], R1) :- !, mx_skip_s(R, R1).
mx_skip_s(R, R).
mx_no_break([t(w, W, _, _)|_]) :- ( W = [C], mx_upper_char(C, C), \+ mx_lower_char(C, C) -> true ; length(W, L), L =< 3, W = [C1|_], mx_lower_char(C1, C1) ).
mx_flush([], S, S) :- !.
mx_flush(CurRev, [sub(B, E, Cs)|S], S) :-
    reverse(CurRev, Ts0), mx_lead_spaces(Ts0, _, Ts1), reverse(Ts1, R1), mx_lead_spaces(R1, _, R2), reverse(R2, Ts),
    ( Ts == [] -> fail ; mx_span(Ts, B, E, Cs) ).

% ---------------------------------------------------------------------------
% Function words (lowercase): mx_sw(Lang, Word)
% ---------------------------------------------------------------------------

mx_sw(L, W) :- mx_swl(L, Ws), memberchk(W, Ws), !.
mx_sw2(L, W) :- mx_swl2(L, Ws), memberchk(W, Ws), !.
mx_sw2(L, W) :- W = [_, _, _, _|_], mx_stems(L, Ss), member(S, Ss), append(S, _, W), !.

%  Stems (prefixes) of frequent words that differ between Ukrainian and Russian,
%  and frequent Turkish stems without telltale letters.
mx_stems(ru, ["руб", "сотрудник", "работ", "встреч", "звон", "после", "этаж", "рост", "цен", "ждал", "нужн", "можн", "сейчас",
    "сегодня", "спасиб", "пожалуйст", "помощ", "хорош", "очень", "город", "деньг", "человек", "ребят", "недел", "купил", "родил", "москв", "минут", "рубл", "сколько", "котор", "потому", "тольк", "сказал",
    "делал", "сдела", "будет", "были", "было", "приходит", "заходит", "ответ", "вопрос", "задач", "проект", "компани",
    "пишит", "напиш", "получ", "отправ", "посмотр", "смотр", "знаешь", "хочешь", "можешь"]).
mx_stems(uk, ["грн", "працівник", "працю", "робот", "зустріч", "дзвон", "після", "поверс", "зростанн", "чекал", "потріб",
    "можна", "зараз", "сьогодні", "дяку", "будь", "допомог", "дуже", "місто", "грош", "людин", "тижн", "тиждень",
    "купив", "народив", "київ", "хвилин", "гривн", "скільки", "котр", "тільки", "сказав",
    "робив", "зроби", "буде", "були", "було", "приходьт", "відповід", "питанн", "завданн", "проєкт", "компані", "пиши",
    "напиш", "отрима", "надісл", "подивис", "дивис", "знаєш", "хочеш", "можеш"]).
mx_stems(tr, ["kilometre", "otur", "kat", "kal", "gel", "git", "yap", "ol", "ara", "bekle", "çalış", "yaşa", "tut", "al", "ver",
    "söyle", "konuş", "bak", "gör", "bil", "iste", "yarın", "bugün", "dün", "hafta", "saat", "dakika", "toplantı",
    "fiyat", "bütçe", "elma", "artış", "sıcaklık", "derece", "lira", "yüzde", "tarih", "doğ", "teşekkür", "lütfen",
    "yardım", "güzel", "kadar", "beri", "sonra", "önce", "için", "ile", "gibi"]).
mx_stems(pl, ["dwust", "trzyst", "czterech", "pięci", "sześci", "siedmi", "ośmi", "dziewięci", "dziesięci",
    "dwudziest", "trzydziest", "czterdziest", "tysiąc", "tysięc", "procent", "spotkan", "miesz", "kosztu", "temperatura", "urodził", "piętr", "wzrost", "pracownik", "dzwoń", "tydzień",
    "kupił", "jabł", "proszę", "przyjd", "dziękuj", "pomoc", "bardzo", "czekal", "wiek", "budżet", "złot",
    "krak", "warszaw", "jutro", "dzisiaj", "wczoraj", "teraz", "potem", "gdzie", "kiedy", "dlaczego", "który"]).
mx_stems(en, ["meet", "cost", "live", "paid", "temperature", "born", "floor", "growth", "employ", "call", "bought",
    "apple", "please", "tomorrow", "thank", "help", "really", "wait", "century", "budget", "million", "london",
    "week", "minute", "hour", "today", "yesterday", "about", "because", "would", "could", "should", "there", "their"]).

mx_swl2(uk, ["зустріч", "робота", "працюю", "працює", "добре", "дякую", "будь", "ласка", "гроші", "додому", "місто",
    "людина", "люди", "сказав", "сказала", "зробити", "робити", "говорити", "можу", "знаю", "будемо", "поїду", "підемо",
    "скільки", "коштує", "коштують", "ціна", "зараз", "тобто", "потрібно", "тому", "якщо", "навіть", "теж", "нічого",
    "щось", "хтось", "завжди", "ніколи", "привіт", "звісно", "звичайно", "також", "цього", "цьому", "цим", "наш",
    "наша", "наше", "наші", "ваш", "ваша", "мій", "моя", "моє", "мої", "твій", "друзі", "ранку", "вечора", "тиждень",
    "місяць", "день", "дні", "днів", "годин", "хвилини", "хвилину", "погода", "сьогодні", "живу", "дуже", "приблизно",
    "століття", "отже", "звіт", "звіті", "запис", "сума", "вартість", "команда", "компанія", "вона", "він"]).
mx_swl2(ru, ["градуса", "градусов", "цельсия", "километров", "километра", "встреча", "встречу", "работа", "работаю", "работает", "хорошо", "спасибо", "пожалуйста", "деньги",
    "домой", "город", "время", "человек", "сказал", "сказала", "сделать", "делать", "говорить", "могу", "знаю",
    "будем", "поеду", "поедем", "пойдём", "пойдем", "стоит", "стоят", "цена", "сейчас", "то", "есть", "нужно",
    "потому", "тоже", "ничего", "что-то", "кто-то", "всегда", "никогда", "привет", "конечно", "этого", "этому",
    "этим", "наш", "наша", "наше", "наши", "ваш", "ваша", "мой", "моя", "моё", "мои", "твой", "друзья", "утра",
    "вечера", "неделя", "неделю", "месяц", "день", "дня", "дней", "часа", "минуты", "минуту", "погода", "живу",
    "хорошая", "хороший", "новый", "новая", "большой", "большая", "примерно", "век", "века", "веке", "итого",
    "всего", "отчёте", "отчете", "данным", "здесь", "вчера", "сегодня"]).
mx_swl2(en, ["be", "say", "said", "go", "going", "went", "like", "people", "good", "other", "look", "come", "back",
    "use", "work", "well", "way", "even", "want", "because", "any", "these", "give", "paid", "pay", "buy", "bought",
    "late", "great", "nice", "cinema", "movie", "home", "office", "morning", "evening", "night", "week", "month",
    "price", "cost", "costs", "money", "free", "born", "live", "lives", "lived", "love", "need", "needs", "next",
    "last", "every", "something", "nothing", "everything", "always", "never", "maybe", "really", "okay", "sorry",
    "hello", "hi", "bye", "weather", "today's", "tonight", "friend", "friends", "family", "city", "street", "number",
    "lot", "much", "many", "few", "little", "big", "small", "best", "better", "same", "own", "while", "where's",
    "there's", "that's", "what's", "we're", "they're", "you're", "can't", "won't", "isn't", "didn't", "doesn't",
    "wait", "start", "starts", "started", "finish", "send", "sent", "check", "team", "project", "plan", "please"]).
mx_swl2(pl, ["kilometrów", "kilometry", "kilometra", "minuty", "minutę", "być", "może", "dobrze", "dzięki", "dziękuję", "proszę", "cześć", "dzień", "dobry", "dobre", "dobra",
    "praca", "pracuję", "pracy", "dom", "domu", "miasto", "mieście", "pieniądze", "czas", "ludzie", "człowiek",
    "mówi", "powiedział", "powiedziała", "idę", "jadę", "będę", "chcę", "muszę", "mogę", "wiem", "zrobić", "spotkanie",
    "bilet", "sklep", "cena", "kosztuje", "bez", "wszystko", "nic", "coś", "ktoś", "tutaj", "zawsze", "nigdy",
    "pogoda", "mieszkam", "mieszka", "jutro", "rano", "wieczorem", "tydzień", "miesiąc", "dni", "godzin", "nowy",
    "nowa", "duży", "duża", "mały", "mała", "jestem", "jesteś", "jesteśmy", "dlatego", "więc", "bo", "potem",
    "przyjaciel", "rodzina", "ulica", "ulicy", "numer", "trochę", "dużo", "mało", "lepiej", "najlepszy", "dobranoc"]).
mx_swl2(tr, ["iyi", "güzel", "hava", "gün", "zaman", "para", "ev", "iş", "okul", "şehir", "insan", "teşekkürler",
    "nasılsın", "geliyorum", "gidiyorum", "başlıyor", "olacak", "istiyorum", "biliyorum", "yapmak", "etmek", "hiç",
    "geç", "erken", "sabah", "akşam", "gece", "hafta", "ay", "fiyat", "ucuz", "pahalı", "arkadaş", "aile", "sokak",
    "numara", "biraz", "büyük", "küçük", "yeni", "eski", "sadece", "bence", "şimdi", "geldi", "gitti", "dedi",
    "yaptı", "oldu", "olsun", "lazım", "gerek", "tabii", "peki", "hadi", "bakalım", "kaldı", "geliyor", "gidiyor"]).

mx_swl(uk, ["о", "об", "і", "й", "та", "що", "це", "як", "не", "він", "вона", "воно", "вони", "ми", "ви", "я", "ти", "але", "або", "бо",
    "від", "для", "про", "при", "після", "через", "є", "був", "була", "було", "були", "буде", "будуть", "також", "дуже",
    "тут", "там", "де", "коли", "чому", "який", "яка", "яке", "які", "цей", "ця", "ці", "його", "її", "їх", "мене",
    "мені", "тобі", "себе", "щоб", "ще", "вже", "лише", "тільки", "ось", "так", "ні", "чи", "з", "із", "зі", "у", "в",
    "на", "до", "по", "за", "над", "під", "між", "без", "біля", "році", "року", "рік", "років", "гривень", "гривні",
    "гривня", "грн", "один", "одна", "одне", "дві", "чотири", "п'ять", "шість", "сім", "вісім", "дев'ять", "десять",
    "двадцять", "тридцять", "сорок", "сто", "тисяча", "тисячі", "тисяч", "мільйон", "мільйони", "мільйонів", "перший",
    "друга", "другий", "третій", "година", "годині", "хвилин", "кілометрів", "відсотків", "сьогодні", "завтра",
    "вчора", "зараз", "потім", "можна", "треба", "має", "мають", "можу", "хочу", "все", "усе", "всі", "усі", "свій"]).
mx_swl(ru, ["и", "что", "это", "как", "не", "он", "она", "оно", "они", "мы", "вы", "я", "ты", "но", "или", "от", "для",
    "о", "об", "при", "после", "через", "есть", "был", "была", "было", "были", "будет", "будут", "также", "очень",
    "здесь", "там", "где", "когда", "почему", "который", "которая", "которое", "которые", "этот", "эта", "эти", "его",
    "её", "ее", "их", "меня", "мне", "тебе", "себя", "чтобы", "ещё", "еще", "уже", "только", "вот", "так", "нет",
    "ли", "с", "со", "у", "в", "во", "на", "до", "по", "за", "над", "под", "между", "без", "около", "году", "года",
    "год", "лет", "рублей", "рубля", "рубль", "руб", "один", "одна", "одно", "две", "четыре", "пять", "шесть", "семь",
    "восемь", "девять", "десять", "двадцать", "тридцать", "сорок", "сто", "тысяча", "тысячи", "тысяч", "миллион",
    "миллиона", "миллионов", "первый", "второй", "третий", "час", "часа", "часов", "минут", "километров",
    "процентов", "сегодня", "завтра", "вчера", "сейчас", "потом", "можно", "нужно", "надо", "хочу", "всё", "все", "свой",
    "если", "тоже", "даже", "чем", "кто", "сколько", "какой", "какая"]).
mx_swl(en, ["the", "a", "an", "and", "of", "to", "in", "is", "are", "was", "were", "be", "been", "for", "on", "with",
    "at", "by", "this", "that", "it", "from", "as", "or", "but", "not", "have", "has", "had", "will", "would", "can",
    "could", "you", "we", "they", "he", "she", "i", "my", "your", "our", "their", "his", "her", "its", "what", "when",
    "where", "why", "how", "who", "which", "there", "here", "about", "after", "before", "all", "some", "more", "most",
    "very", "just", "also", "so", "if", "then", "than", "do", "does", "did", "pm", "am", "one", "two", "three", "four",
    "five", "six", "seven", "eight", "nine", "ten", "twenty", "thirty", "hundred", "thousand", "million", "billion",
    "first", "second", "third", "dollars", "dollar", "percent", "minutes", "hours", "miles", "today", "tomorrow",
    "yesterday", "now", "then", "please", "thanks", "thank", "yes", "no", "meeting", "call", "me", "us", "them", "him",
    "should", "may", "might", "must", "into", "over", "under", "between", "until", "up", "out", "only", "new", "time",
    "year", "years", "day", "days", "get", "got", "make", "see", "know", "think", "let's", "it's", "i'm", "don't"]).
mx_swl(pl, ["i", "w", "z", "na", "do", "od", "że", "się", "jest", "są", "nie", "to", "ten", "ta", "te", "jak", "ale",
    "dla", "po", "przez", "przy", "jestem", "był", "była", "było", "będzie", "też", "także", "bardzo", "już",
    "jeszcze", "tylko", "co", "czy", "gdzie", "kiedy", "dlaczego", "który", "która", "które", "oraz", "lub", "albo", "o",
    "u", "za", "pod", "nad", "przed", "między", "roku", "lat", "lata", "złotych", "zł", "tak", "mam", "ma", "mamy",
    "nasz", "mój", "jego", "jej", "ich", "mnie", "mi", "ci", "go", "około", "według", "jeden", "jedna", "jedno", "dwa",
    "dwie", "trzy", "cztery", "pięć", "sześć", "siedem", "osiem", "dziewięć", "dziesięć", "dwadzieścia",
    "trzydzieści", "sto", "tysiąc", "tysiące", "tysięcy", "milion", "miliony", "milionów", "pierwszy", "drugi",
    "trzeci", "godzina", "godzinie", "minut", "procent", "dzisiaj", "dziś", "jutro", "wczoraj", "teraz", "potem",
    "można", "trzeba", "chcę", "wszystko", "wszyscy", "swój", "jeśli", "jeżeli", "nawet", "niż", "kto", "ile",
    "jaki", "jaka", "się", "we", "ze", "aby", "żeby", "gdy", "jako", "tego", "tym", "tej", "tu", "tam", "pan", "pani"]).
mx_swl(tr, ["seksen", "doksan", "ikinci", "beşinci", "birinci", "ve", "bir", "bu", "şu", "o", "da", "de", "ile", "için", "gibi", "ama", "fakat", "veya", "ya", "çok", "daha",
    "en", "ne", "mi", "mı", "mu", "mü", "var", "yok", "ben", "sen", "biz", "siz", "onlar", "olarak", "olan", "oldu",
    "olur", "her", "kadar", "sonra", "önce", "yıl", "yılında", "saat", "saatte", "lira", "tl", "dakika", "iki", "üç",
    "dört", "beş", "altı", "yedi", "sekiz", "dokuz", "on", "yirmi", "otuz", "kırk", "elli", "yüz", "bin", "milyon",
    "milyar", "birinci", "ikinci", "üçüncü", "yüzde", "bugün", "yarın", "dün", "şimdi", "evet", "hayır", "değil",
    "ise", "ki", "çünkü", "nasıl", "neden", "nerede", "kim", "hangi", "kaç", "bunu", "bunun", "şey", "çok", "az",
    "benim", "senin", "onun", "bizim", "toplantı", "lütfen", "teşekkür", "merhaba", "tamam"]).

% ---------------------------------------------------------------------------
% Number words by language (generated by tests/numwords_gen.py; do not edit)
% ---------------------------------------------------------------------------

mx_numw('altmış', [tr]).
mx_numw('altmışıncı', [tr]).
mx_numw('altı', [tr]).
mx_numw('altıncı', [tr]).
mx_numw('beş', [tr]).
mx_numw('beşinci', [tr]).
mx_numw('billion', [en]).
mx_numw('billionth', [en]).
mx_numw('bin', [tr]).
mx_numw('bininci', [tr]).
mx_numw('bir', [tr]).
mx_numw('birinci', [tr]).
mx_numw('czterdziestego', [pl]).
mx_numw('czterdziestoma', [pl]).
mx_numw('czterdziestu', [pl]).
mx_numw('czterdziestym', [pl]).
mx_numw('czterdzieści', [pl]).
mx_numw('czterech', [pl]).
mx_numw('czterechsetnego', [pl]).
mx_numw('czterechsetnym', [pl]).
mx_numw('czterema', [pl]).
mx_numw('czternastego', [pl]).
mx_numw('czternastej', [pl]).
mx_numw('czternastoma', [pl]).
mx_numw('czternastu', [pl]).
mx_numw('czternastym', [pl]).
mx_numw('czternaście', [pl]).
mx_numw('cztery', [pl]).
mx_numw('czterysta', [pl]).
mx_numw('czterystoma', [pl]).
mx_numw('czterystu', [pl]).
mx_numw('czwartego', [pl]).
mx_numw('czwartej', [pl]).
mx_numw('czwartym', [pl]).
mx_numw('doksan', [tr]).
mx_numw('doksanıncı', [tr]).
mx_numw('dokuz', [tr]).
mx_numw('dokuzuncu', [tr]).
mx_numw('drugiego', [pl]).
mx_numw('drugiej', [pl]).
mx_numw('drugim', [pl]).
mx_numw('dwa', [pl]).
mx_numw('dwadzieścia', [pl]).
mx_numw('dwanaście', [pl]).
mx_numw('dwieście', [pl]).
mx_numw('dwoma', [pl]).
mx_numw('dwudziestego', [pl]).
mx_numw('dwudziestej', [pl]).
mx_numw('dwudziestoma', [pl]).
mx_numw('dwudziestu', [pl]).
mx_numw('dwudziestym', [pl]).
mx_numw('dwumilionowego', [pl]).
mx_numw('dwumilionowym', [pl]).
mx_numw('dwunastego', [pl]).
mx_numw('dwunastej', [pl]).
mx_numw('dwunastoma', [pl]).
mx_numw('dwunastu', [pl]).
mx_numw('dwunastym', [pl]).
mx_numw('dwusetnego', [pl]).
mx_numw('dwusetnym', [pl]).
mx_numw('dwustoma', [pl]).
mx_numw('dwustu', [pl]).
mx_numw('dwutysięcznego', [pl]).
mx_numw('dwutysięcznym', [pl]).
mx_numw('dwóch', [pl]).
mx_numw('dziesiątego', [pl]).
mx_numw('dziesiątej', [pl]).
mx_numw('dziesiątym', [pl]).
mx_numw('dziesięcioma', [pl]).
mx_numw('dziesięciu', [pl]).
mx_numw('dziesięć', [pl]).
mx_numw('dziewiątego', [pl]).
mx_numw('dziewiątej', [pl]).
mx_numw('dziewiątym', [pl]).
mx_numw('dziewięcioma', [pl]).
mx_numw('dziewięciu', [pl]).
mx_numw('dziewięciuset', [pl]).
mx_numw('dziewiętnastego', [pl]).
mx_numw('dziewiętnastej', [pl]).
mx_numw('dziewiętnastoma', [pl]).
mx_numw('dziewiętnastu', [pl]).
mx_numw('dziewiętnastym', [pl]).
mx_numw('dziewiętnaście', [pl]).
mx_numw('dziewięć', [pl]).
mx_numw('dziewięćdziesiąt', [pl]).
mx_numw('dziewięćdziesiątego', [pl]).
mx_numw('dziewięćdziesiątym', [pl]).
mx_numw('dziewięćdziesięcioma', [pl]).
mx_numw('dziewięćdziesięciu', [pl]).
mx_numw('dziewięćset', [pl]).
mx_numw('dziewięćsetnego', [pl]).
mx_numw('dziewięćsetnym', [pl]).
mx_numw('dördüncü', [tr]).
mx_numw('dört', [tr]).
mx_numw('eight', [en]).
mx_numw('eighteen', [en]).
mx_numw('eighteenth', [en]).
mx_numw('eighth', [en]).
mx_numw('eightieth', [en]).
mx_numw('eighty', [en]).
mx_numw('eleven', [en]).
mx_numw('eleventh', [en]).
mx_numw('elli', [tr]).
mx_numw('ellinci', [tr]).
mx_numw('fifteen', [en]).
mx_numw('fifteenth', [en]).
mx_numw('fifth', [en]).
mx_numw('fiftieth', [en]).
mx_numw('fifty', [en]).
mx_numw('first', [en]).
mx_numw('five', [en]).
mx_numw('fortieth', [en]).
mx_numw('forty', [en]).
mx_numw('four', [en]).
mx_numw('fourteen', [en]).
mx_numw('fourteenth', [en]).
mx_numw('fourth', [en]).
mx_numw('hundred', [en]).
mx_numw('hundredth', [en]).
mx_numw('iki', [tr]).
mx_numw('ikinci', [tr]).
mx_numw('jeden', [pl]).
mx_numw('jedenastego', [pl]).
mx_numw('jedenastej', [pl]).
mx_numw('jedenastoma', [pl]).
mx_numw('jedenastu', [pl]).
mx_numw('jedenastym', [pl]).
mx_numw('jedenaście', [pl]).
mx_numw('jednego', [pl]).
mx_numw('jednym', [pl]).
mx_numw('kırk', [tr]).
mx_numw('kırkıncı', [tr]).
mx_numw('miliard', [pl]).
mx_numw('miliarda', [pl]).
mx_numw('miliardem', [pl]).
mx_numw('miliardowego', [pl]).
mx_numw('miliardowym', [pl]).
mx_numw('milion', [pl]).
mx_numw('miliona', [pl]).
mx_numw('milionami', [pl]).
mx_numw('milionem', [pl]).
mx_numw('milionowego', [pl]).
mx_numw('milionowym', [pl]).
mx_numw('miliony', [pl]).
mx_numw('milionów', [pl]).
mx_numw('million', [en]).
mx_numw('millionth', [en]).
mx_numw('milyar', [tr]).
mx_numw('milyarıncı', [tr]).
mx_numw('milyon', [tr]).
mx_numw('milyonuncu', [tr]).
mx_numw('nine', [en]).
mx_numw('nineteen', [en]).
mx_numw('nineteenth', [en]).
mx_numw('ninetieth', [en]).
mx_numw('ninety', [en]).
mx_numw('ninth', [en]).
mx_numw('oh', [en]).
mx_numw('on', [tr]).
mx_numw('one', [en]).
mx_numw('onuncu', [tr]).
mx_numw('osiem', [pl]).
mx_numw('osiemdziesiąt', [pl]).
mx_numw('osiemdziesiątego', [pl]).
mx_numw('osiemdziesiątym', [pl]).
mx_numw('osiemdziesięcioma', [pl]).
mx_numw('osiemdziesięciu', [pl]).
mx_numw('osiemnastego', [pl]).
mx_numw('osiemnastej', [pl]).
mx_numw('osiemnastoma', [pl]).
mx_numw('osiemnastu', [pl]).
mx_numw('osiemnastym', [pl]).
mx_numw('osiemnaście', [pl]).
mx_numw('osiemset', [pl]).
mx_numw('osiemsetnego', [pl]).
mx_numw('osiemsetnym', [pl]).
mx_numw('otuz', [tr]).
mx_numw('otuzuncu', [tr]).
mx_numw('ośmioma', [pl]).
mx_numw('ośmiu', [pl]).
mx_numw('ośmiuset', [pl]).
mx_numw('pierwszego', [pl]).
mx_numw('pierwszej', [pl]).
mx_numw('pierwszym', [pl]).
mx_numw('piątego', [pl]).
mx_numw('piątej', [pl]).
mx_numw('piątym', [pl]).
mx_numw('pięcioma', [pl]).
mx_numw('pięciomilionowego', [pl]).
mx_numw('pięciomilionowym', [pl]).
mx_numw('pięciotysięcznego', [pl]).
mx_numw('pięciotysięcznym', [pl]).
mx_numw('pięciu', [pl]).
mx_numw('pięciuset', [pl]).
mx_numw('piętnastego', [pl]).
mx_numw('piętnastej', [pl]).
mx_numw('piętnastoma', [pl]).
mx_numw('piętnastu', [pl]).
mx_numw('piętnastym', [pl]).
mx_numw('piętnaście', [pl]).
mx_numw('pięć', [pl]).
mx_numw('pięćdziesiąt', [pl]).
mx_numw('pięćdziesiątego', [pl]).
mx_numw('pięćdziesiątym', [pl]).
mx_numw('pięćdziesięcioma', [pl]).
mx_numw('pięćdziesięciu', [pl]).
mx_numw('pięćset', [pl]).
mx_numw('pięćsetnego', [pl]).
mx_numw('pięćsetnym', [pl]).
mx_numw('second', [en]).
mx_numw('sekiz', [tr]).
mx_numw('sekizinci', [tr]).
mx_numw('seksen', [tr]).
mx_numw('sekseninci', [tr]).
mx_numw('setnego', [pl]).
mx_numw('setnym', [pl]).
mx_numw('seven', [en]).
mx_numw('seventeen', [en]).
mx_numw('seventeenth', [en]).
mx_numw('seventh', [en]).
mx_numw('seventieth', [en]).
mx_numw('seventy', [en]).
mx_numw('siedem', [pl]).
mx_numw('siedemdziesiąt', [pl]).
mx_numw('siedemdziesiątego', [pl]).
mx_numw('siedemdziesiątym', [pl]).
mx_numw('siedemdziesięcioma', [pl]).
mx_numw('siedemdziesięciu', [pl]).
mx_numw('siedemnastego', [pl]).
mx_numw('siedemnastej', [pl]).
mx_numw('siedemnastoma', [pl]).
mx_numw('siedemnastu', [pl]).
mx_numw('siedemnastym', [pl]).
mx_numw('siedemnaście', [pl]).
mx_numw('siedemset', [pl]).
mx_numw('siedemsetnego', [pl]).
mx_numw('siedemsetnym', [pl]).
mx_numw('siedmioma', [pl]).
mx_numw('siedmiu', [pl]).
mx_numw('siedmiuset', [pl]).
mx_numw('six', [en]).
mx_numw('sixteen', [en]).
mx_numw('sixteenth', [en]).
mx_numw('sixth', [en]).
mx_numw('sixtieth', [en]).
mx_numw('sixty', [en]).
mx_numw('siódmego', [pl]).
mx_numw('siódmej', [pl]).
mx_numw('siódmym', [pl]).
mx_numw('sto', [pl]).
mx_numw('stoma', [pl]).
mx_numw('stu', [pl]).
mx_numw('szesnastego', [pl]).
mx_numw('szesnastej', [pl]).
mx_numw('szesnastoma', [pl]).
mx_numw('szesnastu', [pl]).
mx_numw('szesnastym', [pl]).
mx_numw('szesnaście', [pl]).
mx_numw('sześcioma', [pl]).
mx_numw('sześciu', [pl]).
mx_numw('sześciuset', [pl]).
mx_numw('sześć', [pl]).
mx_numw('sześćdziesiąt', [pl]).
mx_numw('sześćdziesiątego', [pl]).
mx_numw('sześćdziesiątym', [pl]).
mx_numw('sześćdziesięcioma', [pl]).
mx_numw('sześćdziesięciu', [pl]).
mx_numw('sześćset', [pl]).
mx_numw('sześćsetnego', [pl]).
mx_numw('sześćsetnym', [pl]).
mx_numw('szóstego', [pl]).
mx_numw('szóstej', [pl]).
mx_numw('szóstym', [pl]).
mx_numw('sıfır', [tr]).
mx_numw('ten', [en]).
mx_numw('tenth', [en]).
mx_numw('third', [en]).
mx_numw('thirteen', [en]).
mx_numw('thirteenth', [en]).
mx_numw('thirtieth', [en]).
mx_numw('thirty', [en]).
mx_numw('thousand', [en]).
mx_numw('thousandth', [en]).
mx_numw('three', [en]).
mx_numw('trzech', [pl]).
mx_numw('trzechsetnego', [pl]).
mx_numw('trzechsetnym', [pl]).
mx_numw('trzeciego', [pl]).
mx_numw('trzeciej', [pl]).
mx_numw('trzecim', [pl]).
mx_numw('trzema', [pl]).
mx_numw('trzy', [pl]).
mx_numw('trzydziestego', [pl]).
mx_numw('trzydziestoma', [pl]).
mx_numw('trzydziestu', [pl]).
mx_numw('trzydziestym', [pl]).
mx_numw('trzydzieści', [pl]).
mx_numw('trzynastego', [pl]).
mx_numw('trzynastej', [pl]).
mx_numw('trzynastoma', [pl]).
mx_numw('trzynastu', [pl]).
mx_numw('trzynastym', [pl]).
mx_numw('trzynaście', [pl]).
mx_numw('trzysta', [pl]).
mx_numw('trzystoma', [pl]).
mx_numw('trzystu', [pl]).
mx_numw('twelfth', [en]).
mx_numw('twelve', [en]).
mx_numw('twentieth', [en]).
mx_numw('twenty', [en]).
mx_numw('two', [en]).
mx_numw('tysiąc', [pl]).
mx_numw('tysiąca', [pl]).
mx_numw('tysiącami', [pl]).
mx_numw('tysiące', [pl]).
mx_numw('tysiącem', [pl]).
mx_numw('tysięcy', [pl]).
mx_numw('tysięcznego', [pl]).
mx_numw('tysięcznym', [pl]).
mx_numw('yedi', [tr]).
mx_numw('yedinci', [tr]).
mx_numw('yetmiş', [tr]).
mx_numw('yetmişinci', [tr]).
mx_numw('yirmi', [tr]).
mx_numw('yirminci', [tr]).
mx_numw('yüz', [tr]).
mx_numw('yüzüncü', [tr]).
mx_numw('zera', [pl]).
mx_numw('zerem', [pl]).
mx_numw('zero', [en, pl]).
mx_numw('zeroth', [en]).
mx_numw('zerze', [pl]).
mx_numw('ósmego', [pl]).
mx_numw('ósmej', [pl]).
mx_numw('ósmym', [pl]).
mx_numw('üç', [tr]).
mx_numw('üçüncü', [tr]).
mx_numw('восемнадцатая', [ru]).
mx_numw('восемнадцати', [ru]).
mx_numw('восемнадцатого', [ru]).
mx_numw('восемнадцатом', [ru]).
mx_numw('восемнадцатую', [ru]).
mx_numw('восемнадцатый', [ru]).
mx_numw('восемнадцать', [ru]).
mx_numw('восемь', [ru]).
mx_numw('восемьдесят', [ru]).
mx_numw('восемьсот', [ru]).
mx_numw('восемьюдесятью', [ru]).
mx_numw('восьма', [uk]).
mx_numw('восьмая', [ru]).
mx_numw('восьми', [ru, uk]).
mx_numw('восьмидесятая', [ru]).
mx_numw('восьмидесяти', [ru]).
mx_numw('восьмидесятого', [ru]).
mx_numw('восьмидесятом', [ru]).
mx_numw('восьмидесятую', [ru]).
mx_numw('восьмидесятый', [ru]).
mx_numw('восьмий', [uk]).
mx_numw('восьмисот', [ru, uk]).
mx_numw('восьмисота', [uk]).
mx_numw('восьмисотая', [ru]).
mx_numw('восьмисотий', [uk]).
mx_numw('восьмисотого', [ru, uk]).
mx_numw('восьмисотом', [ru]).
mx_numw('восьмисотому', [uk]).
mx_numw('восьмисотою', [uk]).
mx_numw('восьмисотої', [uk]).
mx_numw('восьмисотую', [ru]).
mx_numw('восьмисотый', [ru]).
mx_numw('восьмого', [ru, uk]).
mx_numw('восьмой', [ru]).
mx_numw('восьмом', [ru]).
mx_numw('восьмому', [uk]).
mx_numw('восьмою', [uk]).
mx_numw('восьмої', [uk]).
mx_numw('восьмую', [ru]).
mx_numw('восьмій', [uk]).
mx_numw('вторая', [ru]).
mx_numw('второго', [ru]).
mx_numw('второй', [ru]).
mx_numw('втором', [ru]).
mx_numw('вторую', [ru]).
mx_numw('вісьмома', [uk]).
mx_numw('вісім', [uk]).
mx_numw('вісімдесят', [uk]).
mx_numw('вісімдесята', [uk]).
mx_numw('вісімдесяти', [uk]).
mx_numw('вісімдесятий', [uk]).
mx_numw('вісімдесятого', [uk]).
mx_numw('вісімдесятому', [uk]).
mx_numw('вісімдесятою', [uk]).
mx_numw('вісімдесятої', [uk]).
mx_numw('вісімдесятьма', [uk]).
mx_numw('вісімнадцята', [uk]).
mx_numw('вісімнадцяти', [uk]).
mx_numw('вісімнадцятий', [uk]).
mx_numw('вісімнадцятого', [uk]).
mx_numw('вісімнадцятому', [uk]).
mx_numw('вісімнадцятою', [uk]).
mx_numw('вісімнадцятої', [uk]).
mx_numw('вісімнадцять', [uk]).
mx_numw('вісімнадцятьма', [uk]).
mx_numw('вісімнадцятій', [uk]).
mx_numw('вісімсот', [uk]).
mx_numw('два', [ru, uk]).
mx_numw('двадцатая', [ru]).
mx_numw('двадцати', [ru]).
mx_numw('двадцатого', [ru]).
mx_numw('двадцатом', [ru]).
mx_numw('двадцатую', [ru]).
mx_numw('двадцатый', [ru]).
mx_numw('двадцать', [ru]).
mx_numw('двадцатью', [ru]).
mx_numw('двадцята', [uk]).
mx_numw('двадцяти', [uk]).
mx_numw('двадцятий', [uk]).
mx_numw('двадцятого', [uk]).
mx_numw('двадцятому', [uk]).
mx_numw('двадцятою', [uk]).
mx_numw('двадцятої', [uk]).
mx_numw('двадцять', [uk]).
mx_numw('двадцятьма', [uk]).
mx_numw('двадцятій', [uk]).
mx_numw('дванадцята', [uk]).
mx_numw('дванадцяти', [uk]).
mx_numw('дванадцятий', [uk]).
mx_numw('дванадцятого', [uk]).
mx_numw('дванадцятому', [uk]).
mx_numw('дванадцятою', [uk]).
mx_numw('дванадцятої', [uk]).
mx_numw('дванадцять', [uk]).
mx_numw('дванадцятьма', [uk]).
mx_numw('дванадцятій', [uk]).
mx_numw('две', [ru]).
mx_numw('двенадцатая', [ru]).
mx_numw('двенадцати', [ru]).
mx_numw('двенадцатого', [ru]).
mx_numw('двенадцатом', [ru]).
mx_numw('двенадцатую', [ru]).
mx_numw('двенадцатый', [ru]).
mx_numw('двенадцать', [ru]).
mx_numw('двести', [ru]).
mx_numw('двома', [uk]).
mx_numw('двох', [uk]).
mx_numw('двохсот', [uk]).
mx_numw('двохсота', [uk]).
mx_numw('двохсотий', [uk]).
mx_numw('двохсотого', [uk]).
mx_numw('двохсотому', [uk]).
mx_numw('двохсотою', [uk]).
mx_numw('двохсотої', [uk]).
mx_numw('двохтисячна', [uk]).
mx_numw('двохтисячний', [uk]).
mx_numw('двохтисячного', [uk]).
mx_numw('двохтисячному', [uk]).
mx_numw('двохтисячною', [uk]).
mx_numw('двохтисячної', [uk]).
mx_numw('двумя', [ru]).
mx_numw('двух', [ru]).
mx_numw('двухмиллионная', [ru]).
mx_numw('двухмиллионного', [ru]).
mx_numw('двухмиллионном', [ru]).
mx_numw('двухмиллионную', [ru]).
mx_numw('двухмиллионный', [ru]).
mx_numw('двухсот', [ru]).
mx_numw('двухсотая', [ru]).
mx_numw('двухсотого', [ru]).
mx_numw('двухсотом', [ru]).
mx_numw('двухсотую', [ru]).
mx_numw('двухсотый', [ru]).
mx_numw('двухтысячная', [ru]).
mx_numw('двухтысячного', [ru]).
mx_numw('двухтысячном', [ru]).
mx_numw('двухтысячную', [ru]).
mx_numw('двухтысячный', [ru]).
mx_numw('дві', [uk]).
mx_numw('двісті', [uk]).
mx_numw('дев\'яноста', [uk]).
mx_numw('дев\'яностий', [uk]).
mx_numw('дев\'яносто', [uk]).
mx_numw('дев\'яностого', [uk]).
mx_numw('дев\'яностому', [uk]).
mx_numw('дев\'яностою', [uk]).
mx_numw('дев\'яностої', [uk]).
mx_numw('дев\'ята', [uk]).
mx_numw('дев\'яти', [uk]).
mx_numw('дев\'ятий', [uk]).
mx_numw('дев\'ятисот', [uk]).
mx_numw('дев\'ятисота', [uk]).
mx_numw('дев\'ятисотий', [uk]).
mx_numw('дев\'ятисотого', [uk]).
mx_numw('дев\'ятисотому', [uk]).
mx_numw('дев\'ятисотою', [uk]).
mx_numw('дев\'ятисотої', [uk]).
mx_numw('дев\'ятнадцята', [uk]).
mx_numw('дев\'ятнадцяти', [uk]).
mx_numw('дев\'ятнадцятий', [uk]).
mx_numw('дев\'ятнадцятого', [uk]).
mx_numw('дев\'ятнадцятому', [uk]).
mx_numw('дев\'ятнадцятою', [uk]).
mx_numw('дев\'ятнадцятої', [uk]).
mx_numw('дев\'ятнадцять', [uk]).
mx_numw('дев\'ятнадцятьма', [uk]).
mx_numw('дев\'ятнадцятій', [uk]).
mx_numw('дев\'ятого', [uk]).
mx_numw('дев\'ятому', [uk]).
mx_numw('дев\'ятою', [uk]).
mx_numw('дев\'ятої', [uk]).
mx_numw('дев\'ятсот', [uk]).
mx_numw('дев\'ять', [uk]).
mx_numw('дев\'ятьма', [uk]).
mx_numw('дев\'ятій', [uk]).
mx_numw('девяноста', [ru]).
mx_numw('девяностая', [ru]).
mx_numw('девяносто', [ru]).
mx_numw('девяностого', [ru]).
mx_numw('девяностом', [ru]).
mx_numw('девяностую', [ru]).
mx_numw('девяностый', [ru]).
mx_numw('девятая', [ru]).
mx_numw('девяти', [ru]).
mx_numw('девятисот', [ru]).
mx_numw('девятисотая', [ru]).
mx_numw('девятисотого', [ru]).
mx_numw('девятисотом', [ru]).
mx_numw('девятисотую', [ru]).
mx_numw('девятисотый', [ru]).
mx_numw('девятнадцатая', [ru]).
mx_numw('девятнадцати', [ru]).
mx_numw('девятнадцатого', [ru]).
mx_numw('девятнадцатом', [ru]).
mx_numw('девятнадцатую', [ru]).
mx_numw('девятнадцатый', [ru]).
mx_numw('девятнадцать', [ru]).
mx_numw('девятого', [ru]).
mx_numw('девятом', [ru]).
mx_numw('девятую', [ru]).
mx_numw('девятый', [ru]).
mx_numw('девять', [ru]).
mx_numw('девятьсот', [ru]).
mx_numw('десята', [uk]).
mx_numw('десятая', [ru]).
mx_numw('десяти', [ru, uk]).
mx_numw('десятий', [uk]).
mx_numw('десятого', [ru, uk]).
mx_numw('десятом', [ru]).
mx_numw('десятому', [uk]).
mx_numw('десятою', [uk]).
mx_numw('десятої', [uk]).
mx_numw('десятую', [ru]).
mx_numw('десятый', [ru]).
mx_numw('десять', [ru, uk]).
mx_numw('десятьма', [uk]).
mx_numw('десятій', [uk]).
mx_numw('друга', [uk]).
mx_numw('другий', [uk]).
mx_numw('другого', [uk]).
mx_numw('другому', [uk]).
mx_numw('другою', [uk]).
mx_numw('другої', [uk]).
mx_numw('другій', [uk]).
mx_numw('миллиард', [ru]).
mx_numw('миллиарда', [ru]).
mx_numw('миллиардная', [ru]).
mx_numw('миллиардного', [ru]).
mx_numw('миллиардном', [ru]).
mx_numw('миллиардную', [ru]).
mx_numw('миллиардный', [ru]).
mx_numw('миллион', [ru]).
mx_numw('миллиона', [ru]).
mx_numw('миллионная', [ru]).
mx_numw('миллионного', [ru]).
mx_numw('миллионном', [ru]).
mx_numw('миллионную', [ru]).
mx_numw('миллионный', [ru]).
mx_numw('миллионов', [ru]).
mx_numw('мільйон', [uk]).
mx_numw('мільйона', [uk]).
mx_numw('мільйонами', [uk]).
mx_numw('мільйони', [uk]).
mx_numw('мільйоном', [uk]).
mx_numw('мільйонів', [uk]).
mx_numw('мільярд', [uk]).
mx_numw('мільярда', [uk]).
mx_numw('мільярдом', [uk]).
mx_numw('ноль', [ru]).
mx_numw('нуле', [ru]).
mx_numw('нулевая', [ru]).
mx_numw('нулевого', [ru]).
mx_numw('нулевой', [ru]).
mx_numw('нулевом', [ru]).
mx_numw('нулевую', [ru]).
mx_numw('нулем', [uk]).
mx_numw('нуль', [uk]).
mx_numw('нульова', [uk]).
mx_numw('нульовий', [uk]).
mx_numw('нульового', [uk]).
mx_numw('нульовому', [uk]).
mx_numw('нульовою', [uk]).
mx_numw('нульової', [uk]).
mx_numw('нуля', [ru, uk]).
mx_numw('нулём', [ru]).
mx_numw('один', [ru, uk]).
mx_numw('одинадцята', [uk]).
mx_numw('одинадцяти', [uk]).
mx_numw('одинадцятий', [uk]).
mx_numw('одинадцятого', [uk]).
mx_numw('одинадцятому', [uk]).
mx_numw('одинадцятою', [uk]).
mx_numw('одинадцятої', [uk]).
mx_numw('одинадцять', [uk]).
mx_numw('одинадцятьма', [uk]).
mx_numw('одинадцятій', [uk]).
mx_numw('одиннадцатая', [ru]).
mx_numw('одиннадцати', [ru]).
mx_numw('одиннадцатого', [ru]).
mx_numw('одиннадцатом', [ru]).
mx_numw('одиннадцатую', [ru]).
mx_numw('одиннадцатый', [ru]).
mx_numw('одиннадцать', [ru]).
mx_numw('одна', [uk]).
mx_numw('одним', [uk]).
mx_numw('одного', [ru, uk]).
mx_numw('п\'ята', [uk]).
mx_numw('п\'ятдесят', [uk]).
mx_numw('п\'ятдесята', [uk]).
mx_numw('п\'ятдесяти', [uk]).
mx_numw('п\'ятдесятий', [uk]).
mx_numw('п\'ятдесятого', [uk]).
mx_numw('п\'ятдесятому', [uk]).
mx_numw('п\'ятдесятою', [uk]).
mx_numw('п\'ятдесятої', [uk]).
mx_numw('п\'ятдесятьма', [uk]).
mx_numw('п\'яти', [uk]).
mx_numw('п\'ятий', [uk]).
mx_numw('п\'ятисот', [uk]).
mx_numw('п\'ятисота', [uk]).
mx_numw('п\'ятисотий', [uk]).
mx_numw('п\'ятисотого', [uk]).
mx_numw('п\'ятисотому', [uk]).
mx_numw('п\'ятисотою', [uk]).
mx_numw('п\'ятисотої', [uk]).
mx_numw('п\'ятитисячна', [uk]).
mx_numw('п\'ятитисячний', [uk]).
mx_numw('п\'ятитисячного', [uk]).
mx_numw('п\'ятитисячному', [uk]).
mx_numw('п\'ятитисячною', [uk]).
mx_numw('п\'ятитисячної', [uk]).
mx_numw('п\'ятнадцята', [uk]).
mx_numw('п\'ятнадцяти', [uk]).
mx_numw('п\'ятнадцятий', [uk]).
mx_numw('п\'ятнадцятого', [uk]).
mx_numw('п\'ятнадцятому', [uk]).
mx_numw('п\'ятнадцятою', [uk]).
mx_numw('п\'ятнадцятої', [uk]).
mx_numw('п\'ятнадцять', [uk]).
mx_numw('п\'ятнадцятьма', [uk]).
mx_numw('п\'ятнадцятій', [uk]).
mx_numw('п\'ятого', [uk]).
mx_numw('п\'ятому', [uk]).
mx_numw('п\'ятою', [uk]).
mx_numw('п\'ятої', [uk]).
mx_numw('п\'ятсот', [uk]).
mx_numw('п\'ять', [uk]).
mx_numw('п\'ятьма', [uk]).
mx_numw('п\'ятій', [uk]).
mx_numw('первая', [ru]).
mx_numw('первого', [ru]).
mx_numw('первом', [ru]).
mx_numw('первую', [ru]).
mx_numw('первый', [ru]).
mx_numw('перша', [uk]).
mx_numw('перший', [uk]).
mx_numw('першого', [uk]).
mx_numw('першому', [uk]).
mx_numw('першою', [uk]).
mx_numw('першої', [uk]).
mx_numw('першій', [uk]).
mx_numw('пятая', [ru]).
mx_numw('пяти', [ru]).
mx_numw('пятидесятая', [ru]).
mx_numw('пятидесяти', [ru]).
mx_numw('пятидесятого', [ru]).
mx_numw('пятидесятом', [ru]).
mx_numw('пятидесятую', [ru]).
mx_numw('пятидесятый', [ru]).
mx_numw('пятимиллионная', [ru]).
mx_numw('пятимиллионного', [ru]).
mx_numw('пятимиллионном', [ru]).
mx_numw('пятимиллионную', [ru]).
mx_numw('пятимиллионный', [ru]).
mx_numw('пятисот', [ru]).
mx_numw('пятисотая', [ru]).
mx_numw('пятисотого', [ru]).
mx_numw('пятисотом', [ru]).
mx_numw('пятисотую', [ru]).
mx_numw('пятисотый', [ru]).
mx_numw('пятитысячная', [ru]).
mx_numw('пятитысячного', [ru]).
mx_numw('пятитысячном', [ru]).
mx_numw('пятитысячную', [ru]).
mx_numw('пятитысячный', [ru]).
mx_numw('пятнадцатая', [ru]).
mx_numw('пятнадцати', [ru]).
mx_numw('пятнадцатого', [ru]).
mx_numw('пятнадцатом', [ru]).
mx_numw('пятнадцатую', [ru]).
mx_numw('пятнадцатый', [ru]).
mx_numw('пятнадцать', [ru]).
mx_numw('пятого', [ru]).
mx_numw('пятом', [ru]).
mx_numw('пятую', [ru]).
mx_numw('пятый', [ru]).
mx_numw('пять', [ru]).
mx_numw('пятьдесят', [ru]).
mx_numw('пятьсот', [ru]).
mx_numw('пятьюдесятью', [ru]).
mx_numw('седьмая', [ru]).
mx_numw('седьмого', [ru]).
mx_numw('седьмой', [ru]).
mx_numw('седьмом', [ru]).
mx_numw('седьмую', [ru]).
mx_numw('семи', [ru, uk]).
mx_numw('семидесятая', [ru]).
mx_numw('семидесяти', [ru]).
mx_numw('семидесятого', [ru]).
mx_numw('семидесятом', [ru]).
mx_numw('семидесятую', [ru]).
mx_numw('семидесятый', [ru]).
mx_numw('семисот', [ru, uk]).
mx_numw('семисота', [uk]).
mx_numw('семисотая', [ru]).
mx_numw('семисотий', [uk]).
mx_numw('семисотого', [ru, uk]).
mx_numw('семисотом', [ru]).
mx_numw('семисотому', [uk]).
mx_numw('семисотою', [uk]).
mx_numw('семисотої', [uk]).
mx_numw('семисотую', [ru]).
mx_numw('семисотый', [ru]).
mx_numw('семнадцатая', [ru]).
mx_numw('семнадцати', [ru]).
mx_numw('семнадцатого', [ru]).
mx_numw('семнадцатом', [ru]).
mx_numw('семнадцатую', [ru]).
mx_numw('семнадцатый', [ru]).
mx_numw('семнадцать', [ru]).
mx_numw('семь', [ru]).
mx_numw('семьдесят', [ru]).
mx_numw('семьсот', [ru]).
mx_numw('семьюдесятью', [ru]).
mx_numw('сорок', [ru, uk]).
mx_numw('сорока', [ru, uk]).
mx_numw('сорокова', [uk]).
mx_numw('сороковая', [ru]).
mx_numw('сороковий', [uk]).
mx_numw('сорокового', [ru, uk]).
mx_numw('сороковой', [ru]).
mx_numw('сороковом', [ru]).
mx_numw('сороковому', [uk]).
mx_numw('сороковою', [uk]).
mx_numw('сорокової', [uk]).
mx_numw('сороковую', [ru]).
mx_numw('сота', [uk]).
mx_numw('сотая', [ru]).
mx_numw('сотий', [uk]).
mx_numw('сотого', [ru, uk]).
mx_numw('сотом', [ru]).
mx_numw('сотому', [uk]).
mx_numw('сотою', [uk]).
mx_numw('сотої', [uk]).
mx_numw('сотую', [ru]).
mx_numw('сотый', [ru]).
mx_numw('ста', [ru, uk]).
mx_numw('сто', [ru, uk]).
mx_numw('сьома', [uk]).
mx_numw('сьомий', [uk]).
mx_numw('сьомого', [uk]).
mx_numw('сьомому', [uk]).
mx_numw('сьомою', [uk]).
mx_numw('сьомої', [uk]).
mx_numw('сьомій', [uk]).
mx_numw('сім', [uk]).
mx_numw('сімдесят', [uk]).
mx_numw('сімдесята', [uk]).
mx_numw('сімдесяти', [uk]).
mx_numw('сімдесятий', [uk]).
mx_numw('сімдесятого', [uk]).
mx_numw('сімдесятому', [uk]).
mx_numw('сімдесятою', [uk]).
mx_numw('сімдесятої', [uk]).
mx_numw('сімдесятьма', [uk]).
mx_numw('сімнадцята', [uk]).
mx_numw('сімнадцяти', [uk]).
mx_numw('сімнадцятий', [uk]).
mx_numw('сімнадцятого', [uk]).
mx_numw('сімнадцятому', [uk]).
mx_numw('сімнадцятою', [uk]).
mx_numw('сімнадцятої', [uk]).
mx_numw('сімнадцять', [uk]).
mx_numw('сімнадцятьма', [uk]).
mx_numw('сімнадцятій', [uk]).
mx_numw('сімсот', [uk]).
mx_numw('тисяч', [uk]).
mx_numw('тисяча', [uk]).
mx_numw('тисячна', [uk]).
mx_numw('тисячний', [uk]).
mx_numw('тисячного', [uk]).
mx_numw('тисячному', [uk]).
mx_numw('тисячною', [uk]).
mx_numw('тисячної', [uk]).
mx_numw('тисячі', [uk]).
mx_numw('тремя', [ru]).
mx_numw('третий', [ru]).
mx_numw('третьего', [ru]).
mx_numw('третьем', [ru]).
mx_numw('третього', [uk]).
mx_numw('третьому', [uk]).
mx_numw('третьою', [uk]).
mx_numw('третьої', [uk]).
mx_numw('третью', [ru]).
mx_numw('третья', [ru]).
mx_numw('третя', [uk]).
mx_numw('третій', [uk]).
mx_numw('три', [ru, uk]).
mx_numw('тридцатая', [ru]).
mx_numw('тридцати', [ru]).
mx_numw('тридцатого', [ru]).
mx_numw('тридцатом', [ru]).
mx_numw('тридцатую', [ru]).
mx_numw('тридцатый', [ru]).
mx_numw('тридцать', [ru]).
mx_numw('тридцатью', [ru]).
mx_numw('тридцята', [uk]).
mx_numw('тридцяти', [uk]).
mx_numw('тридцятий', [uk]).
mx_numw('тридцятого', [uk]).
mx_numw('тридцятому', [uk]).
mx_numw('тридцятою', [uk]).
mx_numw('тридцятої', [uk]).
mx_numw('тридцять', [uk]).
mx_numw('тридцятьма', [uk]).
mx_numw('тринадцатая', [ru]).
mx_numw('тринадцати', [ru]).
mx_numw('тринадцатого', [ru]).
mx_numw('тринадцатом', [ru]).
mx_numw('тринадцатую', [ru]).
mx_numw('тринадцатый', [ru]).
mx_numw('тринадцать', [ru]).
mx_numw('тринадцята', [uk]).
mx_numw('тринадцяти', [uk]).
mx_numw('тринадцятий', [uk]).
mx_numw('тринадцятого', [uk]).
mx_numw('тринадцятому', [uk]).
mx_numw('тринадцятою', [uk]).
mx_numw('тринадцятої', [uk]).
mx_numw('тринадцять', [uk]).
mx_numw('тринадцятьма', [uk]).
mx_numw('тринадцятій', [uk]).
mx_numw('триста', [ru, uk]).
mx_numw('трьома', [uk]).
mx_numw('трьох', [uk]).
mx_numw('трьохсот', [uk]).
mx_numw('трьохсота', [uk]).
mx_numw('трьохсотий', [uk]).
mx_numw('трьохсотого', [uk]).
mx_numw('трьохсотому', [uk]).
mx_numw('трьохсотою', [uk]).
mx_numw('трьохсотої', [uk]).
mx_numw('трёх', [ru]).
mx_numw('трёхсот', [ru]).
mx_numw('трёхсотая', [ru]).
mx_numw('трёхсотого', [ru]).
mx_numw('трёхсотом', [ru]).
mx_numw('трёхсотую', [ru]).
mx_numw('трёхсотый', [ru]).
mx_numw('тысяч', [ru]).
mx_numw('тысяча', [ru]).
mx_numw('тысячи', [ru]).
mx_numw('тысячная', [ru]).
mx_numw('тысячного', [ru]).
mx_numw('тысячном', [ru]).
mx_numw('тысячную', [ru]).
mx_numw('тысячный', [ru]).
mx_numw('четверта', [uk]).
mx_numw('четвертий', [uk]).
mx_numw('четвертого', [uk]).
mx_numw('четвертому', [uk]).
mx_numw('четвертою', [uk]).
mx_numw('четвертої', [uk]).
mx_numw('четвертій', [uk]).
mx_numw('четвёртая', [ru]).
mx_numw('четвёртого', [ru]).
mx_numw('четвёртом', [ru]).
mx_numw('четвёртую', [ru]).
mx_numw('четвёртый', [ru]).
mx_numw('четыре', [ru]).
mx_numw('четыреста', [ru]).
mx_numw('четырнадцатая', [ru]).
mx_numw('четырнадцати', [ru]).
mx_numw('четырнадцатого', [ru]).
mx_numw('четырнадцатом', [ru]).
mx_numw('четырнадцатую', [ru]).
mx_numw('четырнадцатый', [ru]).
mx_numw('четырнадцать', [ru]).
mx_numw('четырьмя', [ru]).
mx_numw('четырьмястами', [ru]).
mx_numw('четырёх', [ru]).
mx_numw('четырёхсот', [ru]).
mx_numw('четырёхсотая', [ru]).
mx_numw('четырёхсотого', [ru]).
mx_numw('четырёхсотом', [ru]).
mx_numw('четырёхсотую', [ru]).
mx_numw('четырёхсотый', [ru]).
mx_numw('чотири', [uk]).
mx_numw('чотириста', [uk]).
mx_numw('чотирма', [uk]).
mx_numw('чотирнадцята', [uk]).
mx_numw('чотирнадцяти', [uk]).
mx_numw('чотирнадцятий', [uk]).
mx_numw('чотирнадцятого', [uk]).
mx_numw('чотирнадцятому', [uk]).
mx_numw('чотирнадцятою', [uk]).
mx_numw('чотирнадцятої', [uk]).
mx_numw('чотирнадцять', [uk]).
mx_numw('чотирнадцятьма', [uk]).
mx_numw('чотирнадцятій', [uk]).
mx_numw('чотирьох', [uk]).
mx_numw('чотирьохсот', [uk]).
mx_numw('чотирьохсота', [uk]).
mx_numw('чотирьохсотий', [uk]).
mx_numw('чотирьохсотого', [uk]).
mx_numw('чотирьохсотому', [uk]).
mx_numw('чотирьохсотою', [uk]).
mx_numw('чотирьохсотої', [uk]).
mx_numw('шестая', [ru]).
mx_numw('шести', [ru, uk]).
mx_numw('шестидесятая', [ru]).
mx_numw('шестидесяти', [ru]).
mx_numw('шестидесятого', [ru]).
mx_numw('шестидесятом', [ru]).
mx_numw('шестидесятую', [ru]).
mx_numw('шестидесятый', [ru]).
mx_numw('шестисот', [ru, uk]).
mx_numw('шестисота', [uk]).
mx_numw('шестисотая', [ru]).
mx_numw('шестисотий', [uk]).
mx_numw('шестисотого', [ru, uk]).
mx_numw('шестисотом', [ru]).
mx_numw('шестисотому', [uk]).
mx_numw('шестисотою', [uk]).
mx_numw('шестисотої', [uk]).
mx_numw('шестисотую', [ru]).
mx_numw('шестисотый', [ru]).
mx_numw('шестнадцатая', [ru]).
mx_numw('шестнадцати', [ru]).
mx_numw('шестнадцатого', [ru]).
mx_numw('шестнадцатом', [ru]).
mx_numw('шестнадцатую', [ru]).
mx_numw('шестнадцатый', [ru]).
mx_numw('шестнадцать', [ru]).
mx_numw('шестого', [ru]).
mx_numw('шестой', [ru]).
mx_numw('шестом', [ru]).
mx_numw('шестую', [ru]).
mx_numw('шесть', [ru]).
mx_numw('шестьдесят', [ru]).
mx_numw('шестьсот', [ru]).
mx_numw('шестьюдесятью', [ru]).
mx_numw('шоста', [uk]).
mx_numw('шостий', [uk]).
mx_numw('шостого', [uk]).
mx_numw('шостому', [uk]).
mx_numw('шостою', [uk]).
mx_numw('шостої', [uk]).
mx_numw('шостій', [uk]).
mx_numw('шістдесят', [uk]).
mx_numw('шістдесята', [uk]).
mx_numw('шістдесяти', [uk]).
mx_numw('шістдесятий', [uk]).
mx_numw('шістдесятого', [uk]).
mx_numw('шістдесятому', [uk]).
mx_numw('шістдесятою', [uk]).
mx_numw('шістдесятої', [uk]).
mx_numw('шістдесятьма', [uk]).
mx_numw('шістнадцята', [uk]).
mx_numw('шістнадцяти', [uk]).
mx_numw('шістнадцятий', [uk]).
mx_numw('шістнадцятого', [uk]).
mx_numw('шістнадцятому', [uk]).
mx_numw('шістнадцятою', [uk]).
mx_numw('шістнадцятої', [uk]).
mx_numw('шістнадцять', [uk]).
mx_numw('шістнадцятьма', [uk]).
mx_numw('шістнадцятій', [uk]).
mx_numw('шістсот', [uk]).
mx_numw('шість', [uk]).
mx_numw('шістьма', [uk]).
