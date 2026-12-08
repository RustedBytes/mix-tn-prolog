:- encoding(utf8).
/*  Code-switched text normalization: Ukrainian, Russian, Turkish, English and
    Polish in one text. SWI-Prolog front end: strings in, strings out.

    normalize(+Text, -Spoken), normalize(+Options, +Text, -Spoken)
    denormalize(+Spoken, -Text), denormalize(+Options, +Spoken, -Text)
    denormalize_asr(+Spoken, -Text), denormalize_asr(+Options, +Spoken, -Text)
    flag_uncertain(+Text, -Spans), flag_uncertain(+Options, +Text, -Spans)
        span(Start, Stop, Text, Reason, Category, Severity), UTF-8 byte offsets
    segments(+Text, -Segs), segments(+Options, +Text, -Segs)
        seg(Lang, Start, Stop, Text, Evidence): the stretches and their language
    tokenize(+Text, -Subs), split_sentences(+Text, -Subs)   sub(Start, Stop, Text)

    Options (Key=Value):
      languages=[uk,ru,tr,en,pl]   the languages that may occur
      default_language=L           for text with no evidence
      foreign_words=switch|host    see mix_lang.pl
      uk=[...], ru=[...], tr=[...], en=[...], pl=[...]
                                   options for that language's normalizer
      fillers(drop), punctuate(true), asr_vocabulary(Words)   ASR (denormalize_asr)

    The text is cut into stretches of one language (mix_lang.pl), each stretch
    goes to its language's library, and the results are put back between the
    original spaces. The Rust crate (rust/) does the same with one Scryer
    machine per language.
*/
:- module(mixtn, [ normalize/2, normalize/3, denormalize/2, denormalize/3, denormalize_asr/2,
                   denormalize_asr/3, flag_uncertain/2, flag_uncertain/3, segments/2, segments/3,
                   tokenize/2, split_sentences/2, warm_up/0,
                   mx_tn_chars/3, mx_itn_chars/3, mx_flag_chars/3 ]).
:- use_module(mix_lang).
:- use_module(langs/uk/tn, []).
:- use_module(langs/uk/pipeline, []).
:- use_module(langs/uk/itn, []).
:- use_module(langs/uk/passes/uncertainty, []).
:- use_module(langs/ru/rutn, []).
:- use_module(langs/tr/trtn, []).
:- use_module(langs/en/entn, []).
:- use_module(langs/pl/pltn, []).

:- initialization(tn:ensure_lexicon).

% ---- strings ---------------------------------------------------------------

normalize(In, Out) :- normalize([], In, Out).
normalize(O0, In, Out) :- opts(O0, O), string_chars(In, Cs), ( once(mx_tn_chars(O, Cs, Os)) -> true ; Os = Cs ), string_chars(Out, Os).
denormalize(In, Out) :- denormalize([], In, Out).
denormalize(O0, In, Out) :- opts(O0, O), string_chars(In, Cs), ( once(mx_itn_chars(O, Cs, Os)) -> true ; Os = Cs ), string_chars(Out, Os).
denormalize_asr(In, Out) :- denormalize_asr([], In, Out).
denormalize_asr(O0, In, Out) :- denormalize([asr|O0], In, Out).
flag_uncertain(In, Spans) :- flag_uncertain([], In, Spans).
flag_uncertain(O0, In, Spans) :-
    opts(O0, O), string_chars(In, Cs), once(mx_flag_chars(O, Cs, S0)), maplist(span_strings, S0, Spans).
segments(In, Segs) :- segments([], In, Segs).
segments(O0, In, Segs) :-
    opts(O0, O), string_chars(In, Cs), once(mx_segments(O, Cs, Ps)),
    findall(seg(L, B, E, T, Ev), ( member(seg(L, B, E, C, Ev), Ps), string_chars(T, C) ), Segs).
tokenize(In, Subs) :- string_chars(In, Cs), mx_tokenize_subs(Cs, S0), maplist(sub_string_, S0, Subs).
split_sentences(In, Subs) :- string_chars(In, Cs), mx_sentence_subs(Cs, S0), maplist(sub_string_, S0, Subs).
sub_string_(sub(A, B, Cs), sub(A, B, S)) :- string_chars(S, Cs).
span_strings(span(A, B, T, R, C, V), span(A, B, TS, RS, C, V)) :- string_chars(TS, T), string_chars(RS, R).

%  Options from SWI callers: strings to chars.
opts(O0, O) :- maplist(opt, O0, O).
opt(asr_vocabulary(Ws0), asr_vocabulary(Ws)) :- !, maplist(text_chars, Ws0, Ws).
opt(O, O).
text_chars(T, Cs) :- ( is_list(T) -> Cs = T ; atom_string(A, T), atom_chars(A, Cs) ).

warm_up :- normalize("1 a 1 і 1 ы 1 ı 1 ą", _), denormalize("one jeden один", _).

% ---- chars: the dispatch the Rust crate mirrors -----------------------------

mx_tn_chars(O, Cs, Out) :-
    mx_segments(O, Cs, Ps),
    maplist(tn_piece(O), Ps, Parts), append(Parts, Out).
tn_piece(_, gap(_, _, C), C).
tn_piece(O, seg(L, _, _, C, _), Out) :- lang_opts(O, L, LO), ( lang_tn(L, LO, C, Out0) -> Out = Out0 ; Out = C ).

mx_itn_chars(O, Cs0, Out) :-
    ( memberchk(asr, O) -> Mode = asr ; Mode = strict ),
    ( Mode == asr, memberchk(fillers(drop), O) -> mx_drop_fillers(Cs0, Cs) ; Cs = Cs0 ),
    mx_segments(O, Cs, Ps),
    ( Mode == asr, memberchk(asr_vocabulary(V), O) -> VO = [asr_vocabulary(V)] ; VO = [] ),
    maplist(itn_piece(Mode, VO), Ps, Parts), append(Parts, Out0),
    (   Mode == asr, memberchk(punctuate(true), O)
    ->  ( member(seg(L1, _, _, _, _), Ps) -> true ; mx_opt(O, default_language, L1) ), mx_punctuate(L1, Out0, Out)
    ;   Out = Out0
    ).
itn_piece(_, _, gap(_, _, C), C).
itn_piece(Mode, VO, seg(L, _, _, C, _), Out) :- ( lang_itn(L, Mode, VO, C, Out0) -> Out = Out0 ; Out = C ).

%  Every language's spans, moved to their place in the whole text, and a
%  language_guess span for each stretch whose language came from the context.
mx_flag_chars(O, Cs, Spans) :-
    mx_segments(O, Cs, Ps),
    findall(S, ( member(seg(L, B, _, C, Ev), Ps), seg_spans(L, B, C, Ev, Ss), member(S, Ss) ), Spans).
seg_spans(L, B, C, Ev, Ss) :-
    mx_byte_len(C, N), E is B + N,
    (   Ev == true -> G = []
    ;   atom_chars(L, LC), atom_chars('language chosen from the context: ', P), append(P, LC, R),
        G = [span(B, E, C, R, language_guess, info)]
    ),
    ( lang_flag(L, C, S0) -> true ; S0 = [] ),
    findall(span(A1, B1, T, Re, Ca, Se), ( member(span(A0, B0, T, Re, Ca, Se), S0), A1 is A0 + B, B1 is B0 + B ), S1),
    append(G, S1, Ss).

lang_opts(O, L, LO) :- ( memberchk(L=LO0, O), is_list(LO0) -> LO = LO0 ; LO = [] ).

% ---- the languages ------------------------------------------------------------

lang_tn(uk, O, C, Out) :- catch(once(( pipeline:preset_options(default, P), append(O, P, O2), pipeline:tn_normalize(O2, C, Out) )), _, fail).
lang_tn(ru, O, C, Out) :- catch(once(ru_tn:ru_normalize(O, C, Out)), _, fail).
lang_tn(tr, O, C, Out) :- catch(once(tr_tn:tr_normalize(O, C, Out)), _, fail).
lang_tn(en, O, C, Out) :- catch(once(en_tn:en_normalize(O, C, Out)), _, fail).
lang_tn(pl, O, C, Out) :- catch(once(pl_tn:pl_normalize(O, C, Out)), _, fail).

lang_itn(uk, strict, _, C, Out) :- catch(once(itn:itn_chars(C, Out)), _, fail).
lang_itn(uk, asr, _, C, Out) :- catch(once(itn:itn_asr_chars([], C, Out)), _, fail).
lang_itn(ru, M, VO, C, Out) :- itn_opts(M, VO, IO), catch(once(ru_itn:ru_itn(IO, C, Out)), _, fail).
lang_itn(tr, M, VO, C, Out) :- itn_opts(M, VO, IO), catch(once(tr_itn:tr_itn(IO, C, Out)), _, fail).
lang_itn(en, M, VO, C, Out) :- itn_opts(M, VO, IO), catch(once(en_itn:en_itn(IO, C, Out)), _, fail).
lang_itn(pl, M, VO, C, Out) :- itn_opts(M, VO, IO), catch(once(pl_itn:pl_itn(IO, C, Out)), _, fail).
itn_opts(strict, _, []).
itn_opts(asr, VO, [asr|VO]).

lang_flag(uk, C, S) :- catch(once(uncertainty:flag_uncertain(none, C, S)), _, fail).
lang_flag(ru, C, S) :- catch(once(( ru_chars:ru_clean_input(C, C1), ru_flag:ru_flag(C1, S) )), _, fail).
lang_flag(tr, C, S) :- catch(once(( tr_chars:tr_clean_input(C, C1), tr_flag:tr_flag(C1, S) )), _, fail).
lang_flag(en, C, S) :- catch(once(( en_chars:en_clean_input(C, C1), en_flag:en_flag(C1, S) )), _, fail).
lang_flag(pl, C, S) :- catch(once(( pl_chars:pl_clean_input(C, C1), pl_flag:pl_flag(C1, S) )), _, fail).
