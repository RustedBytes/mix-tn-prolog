:- encoding(utf8).
% Run: swipl -g run_tests -t halt tests/unit.pl
:- use_module('../mixtn').
:- use_module(library(plunit)).

:- begin_tests(segments).
langs(T, Ls) :- segments(T, Segs), findall(L, member(seg(L, _, _, _, _), Segs), Ls).
test(scripts) :- langs("Привіт, how are you?", Ls), assertion(Ls == [uk, en]).
test(letters) :- langs("Это хорошо. Це добре.", Ls), assertion(Ls == [ru, uk]).
test(latin) :- langs("Dzień dobry. Günaydın. Good morning.", Ls), assertion(Ls == [pl, tr, en]).
test(number_with_noun) :- langs("I paid 100 złotych za bilet.", Ls), assertion(Ls == [en, pl]).
test(number_before_comma) :- segments("Встреча в 14:30, then at 7 pm.", [seg(ru, 0, B, T, _)|_]), assertion(T == "Встреча в 14:30,"), assertion(B == 24).
test(units_stay) :- langs("Мы купили 5 kg яблок.", Ls), assertion(Ls == [ru]).
test(acronyms_stay) :- langs("Він працює в IT з 2015 року.", Ls), assertion(Ls == [uk]).
test(only_two) :- segments([languages=[ru, en]], "Це добре. That is good.", S), findall(L, member(seg(L, _, _, _, _), S), Ls), assertion(Ls == [ru, en]).
test(host) :- segments([foreign_words=host], "Купил iPhone вчера.", S), findall(L, member(seg(L, _, _, _, _), S), Ls), assertion(Ls == [ru]).
:- end_tests(segments).

:- begin_tests(api).
test(tn) :- normalize("Mam spotkanie o 15:00, потом поеду домой.", O), assertion(O == "Mam spotkanie o piętnastej, потом поеду домой.").
test(language_options) :- normalize([languages=[ru], ru=[range_style=from_to]], "5-7 кг.", O), assertion(O == "от пяти до семи килограммов.").
test(itn) :- denormalize("mam spotkanie o piętnastej потом поеду домой", O), assertion(O == "mam spotkanie o 15:00 потом поеду домой").
test(asr) :- denormalize_asr([fillers(drop), punctuate(true)], "um can you call me at half past three а потом в семь вечера", O),
    assertion(O == "Can you call me at 3:30 а потом в 7 вечера?").
test(flag_offsets) :- flag_uncertain("Это 05.06.2024.", [span(A, B, T, _, C, _)|_]), assertion(A-B-T-C == 7-17-"05.06.2024"-date_order).
test(sentences) :- split_sentences("Привіт. Hello! Cześć?", S), length(S, N), assertion(N == 3).
:- end_tests(api).
