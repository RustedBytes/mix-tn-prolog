:- encoding(utf8).
/*  SWI-Prolog front end: strings in, strings out.

    normalize(+Text, -Spoken)                  written -> spoken (TN)
    normalize(+Options, +Text, -Spoken)        Options: [range_style=ile, letters=tdk, ...]
    denormalize(+Spoken, -Text)                spoken -> written (ITN), checked by TN read-back
    denormalize(+Options, +Spoken, -Text)      Options: as for denormalize_asr
    denormalize_asr(+Spoken, -Text)            ITN for speech recognizer output
    denormalize_asr(+Options, +Spoken, -Text)  Options: fillers(drop), punctuate(true),
                                               asr_vocabulary(Words), currency_symbols(true)
    flag_uncertain(+Text, -Spans)              judgement calls: span(Start, Stop, Text, Reason, Category, Severity)
    tokenize(+Text, -Tokens)                   sub(ByteStart, ByteStop, Text) items
    split_sentences(+Text, -Sentences)         sub(ByteStart, ByteStop, Text) items
    normalize_batch(+Options, +Texts, -Outs), denormalize_batch(+Texts, -Outs),
    denormalize_asr_batch(+Options, +Texts, -Outs): in parallel, one thread per CPU

    The same .pl files run on Scryer Prolog inside Rust (see rust/).
*/
:- module(entn, [ normalize/2, normalize/3, denormalize/2, denormalize/3, denormalize_asr/2, denormalize_asr/3,
                  tokenize/2, split_sentences/2, normalize_batch/3, denormalize_batch/2,
                  denormalize_asr_batch/3, warm_up/0, flag_uncertain/2 ]).
:- use_module(en_tn).
:- use_module(en_itn).
:- use_module(en_tokens).
:- use_module(en_flag).
:- use_module(lib/en_chars).

normalize(In, Out) :- normalize([], In, Out).
normalize(Opts0, In, Out) :-
    maplist(opt_chars, Opts0, Opts),
    string_chars(In, Cs), ( once(en_normalize(Opts, Cs, Os)) -> true ; Os = Cs ), string_chars(Out, Os).

denormalize(In, Out) :- denormalize([], In, Out).
denormalize(Opts, In, Out) :- string_chars(In, Cs), ( once(en_itn(Opts, Cs, Os)) -> true ; Os = Cs ), string_chars(Out, Os).
denormalize_asr(In, Out) :- denormalize_asr([], In, Out).
denormalize_asr(Opts0, In, Out) :-
    maplist(opt_chars, Opts0, Opts),
    string_chars(In, Cs), ( once(en_itn([asr|Opts], Cs, Os)) -> true ; Os = Cs ), string_chars(Out, Os).

%  Strings in options (vocabularies) become char lists.
opt_chars(asr_vocabulary(Ws0), asr_vocabulary(Ws)) :- !, maplist(text_chars, Ws0, Ws).
opt_chars(vocabulary=Ps0, vocabulary=Ps) :- !, maplist(pair_chars, Ps0, Ps).
opt_chars(O, O).
pair_chars(K0-V0, K-V) :- text_chars(K0, K1), en_lower(K1, K), text_chars(V0, V).
text_chars(T, Cs) :- ( is_list(T) -> Cs = T ; atom_string(A, T), atom_chars(A, Cs) ).

tokenize(In, Subs) :- string_chars(In, Cs), en_tokenize_subs(Cs, S0), maplist(sub_string_, S0, Subs).
split_sentences(In, Subs) :- string_chars(In, Cs), en_sentence_subs(Cs, S0), maplist(sub_string_, S0, Subs).
sub_string_(sub(A, B, Cs), sub(A, B, S)) :- string_chars(S, Cs).

%  flag_uncertain(+Text, -Spans): span(Start, Stop, Text, Reason, Category, Severity),
%  UTF-8 byte offsets; see en_flag.pl.
flag_uncertain(In, Spans) :-
    string_chars(In, Cs0), en_clean_input(Cs0, Cs), once(en_flag(Cs, S0)), maplist(span_strings, S0, Spans).
span_strings(span(A, B, T, R, C, V), span(A, B, TS, RS, C, V)) :- string_chars(TS, T), string_chars(RS, R).

normalize_batch(Opts, Ins, Outs) :- concurrent_maplist(normalize(Opts), Ins, Outs).
denormalize_batch(Ins, Outs) :- concurrent_maplist(denormalize, Ins, Outs).
denormalize_asr_batch(Opts, Ins, Outs) :- concurrent_maplist(denormalize_asr(Opts), Ins, Outs).

warm_up :- normalize("1", _), denormalize("bir", _).
