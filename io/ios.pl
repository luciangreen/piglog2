%% io/ios.pl
%% swipl io/ios.pl make    write io/ios.txt (200 recorded runs)
%% swipl io/ios.pl check   re-run them and fail if any output changed
%%
%% Each run: the claim piglog_prove/4 derives for the converted clause, the
%% answers of the source and of the converted program, and the verdict:
%% same (equal answer lists) or subset (every converted answer is a source
%% answer). A claim of same_answers with any verdict but same is a failure.

:- initialization(main, main).

:- prolog_load_context(directory, D), atom_concat(D, '/..', R),
   asserta(user:file_search_path(piglog, R)).
:- use_module(piglog(piglog2)).
:- use_module(piglog(piglog2_safety)).
:- use_module(cases).
:- use_module(library(time)).

main :-
    current_prolog_flag(argv, Argv),
    ( Argv = [Cmd|_] -> true ; Cmd = check ),
    module_property(io_cases, file(F)), file_directory_name(F, Dir),
    atom_concat(Dir, '/ios.txt', Txt),
    run(Cmd, Txt).

run(make, Txt) :-
    all_runs(Runs),
    setup_call_cleanup(open(Txt, write, S),
                       forall(member(R, Runs), format(S, "~q.~n", [R])),
                       close(S)),
    length(Runs, N), format("wrote ~w runs to ~w~n", [N, Txt]),
    check_claims(Runs).
run(check, Txt) :-
    read_file(Txt, Recorded),
    all_runs(Runs),
    length(Recorded, NR), length(Runs, N),
    ( NR =:= N -> true ; format("~w recorded, ~w now~n", [NR, N]), halt(1) ),
    findall(I, ( nth1(I, Runs, R), nth1(I, Recorded, R0), R \=@= R0 ), Bad),
    (   Bad == []
    ->  format("all ~w recorded runs match~n", [N]), check_claims(Runs)
    ;   format("changed runs: ~w~n", [Bad]), halt(1)
    ).

check_claims(Runs) :-
    findall(N, ( member(io(N, _, _, Claim, _, _, V), Runs), \+ consistent(Claim, V) ), Bad),
    (   Bad == [] -> format("every verdict agrees with its claim~n")
    ;   format("verdicts that contradict their claim: ~w~n", [Bad]), halt(1)
    ).

consistent(converted(same_answers, _), same).
consistent(converted(same_answers_if_terminating, _), same).
consistent(converted(answer_subset, _), same).
consistent(converted(answer_subset, _), subset).
consistent(unchanged, same).
consistent(reverted(_), same).

all_runs(Runs) :-
    programs(Ps),
    findall(R, ( nth1(K, Ps, Name-Terms), prog_runs(K, Name, Terms, R) ), Runs).

prog_runs(K, Name, Terms, Run) :-
    reset_decls,
    piglog_prove(terms(Terms), [_|Steps], Gen, [auto_time(false)]),
    reset_decls,
    memberchk(clause(_, p/_, Claim), Steps),
    atom_concat(src_, K, MS), atom_concat(gen_, K, MG),
    load_module(MS, Terms), load_module(MG, Gen),
    case(N, Name, Query, Template),
    answers(MS, Query, Template, A1),
    answers(MG, Query, Template, A2),
    verdict(A1, A2, V),
    Run = io(N, Name, Query, Claim, source(A1), converted(A2), V).

reset_decls :-
    forall(member(P, [piglog_user_mode/2, piglog_user_long/1, piglog_user_cost/2,
                      piglog_user_thread_safe/1, piglog_user_thread_unsafe/1,
                      piglog_user_deterministic/1, piglog_user_terminates/1]),
           ( P = F/A, functor(H, F, A), retractall(piglog2_safety:H) )).

load_module(M, Terms) :-
    forall(( member(T, Terms), T \= (:- _) ), ( M:retractall(T) -> true ; true )),
    forall(( member(T, Terms), T \= (:- _) ), assertz(M:T)).

answers(M, Q, T, As) :-
    catch(call_with_time_limit(10, findall(T, M:Q, As0)), E, As0 = error(E)),
    ( As0 = error(time_limit_exceeded) -> As = timeout ; As = As0 ).

verdict(A, A, same) :- !.
verdict(A1, A2, subset) :- is_list(A1), is_list(A2), forall(member(X, A2), memberchk(X, A1)), !.
verdict(_, _, different).

read_file(F, Ts) :-
    setup_call_cleanup(open(F, read, S), read_terms(S, Ts), close(S)).
read_terms(S, Ts) :-
    read_term(S, T, []),
    ( T == end_of_file -> Ts = [] ; Ts = [T|R], read_terms(S, R) ).
