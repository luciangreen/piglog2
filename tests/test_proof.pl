%% test_proof.pl
%% Tests for the equivalence proofs (piglog2_proof).

:- use_module(library(plunit)).
:- use_module('../piglog2').
:- use_module('../piglog2_safety').
:- use_module('../piglog2_proof').

:- begin_tests(proof).

reset :-
    retractall(piglog2_safety:piglog_user_mode(_, _)),
    retractall(piglog2_safety:piglog_user_long(_)),
    retractall(piglog2_safety:piglog_user_cost(_, _)),
    retractall(piglog2_safety:piglog_user_thread_safe(_)),
    retractall(piglog2_safety:piglog_user_thread_unsafe(_)),
    retractall(piglog2_safety:piglog_user_deterministic(_)),
    retractall(piglog2_safety:piglog_user_terminates(_)).

prove(Terms, Steps, Gen) :-
    reset,
    piglog_prove(terms(Terms), [piglog_proof(1)|Steps], Gen, [auto_time(false)]),
    reset.

claim_of(Steps, PI, Claim) :- memberchk(clause(_, PI, Claim), Steps).

%% Two det, terminating workers on a shared head argument.
workers([ (:- piglog_cost(wa/2, 40.0)), (:- piglog_cost(wb/2, 40.0)),
          (p(X, A, B) :- wa(X, A), wb(X, B)),
          (wa(L, S) :- sum_list(L, S)),
          (wb(L, N) :- length(L, N)) ]).

test(det_terminating_workers_same_answers) :-
    workers(T), prove(T, Steps, _),
    claim_of(Steps, p/3, converted(same_answers, [])).

test(mode_declaration_is_an_assumption) :-
    workers(T0), prove([(:- piglog_mode(p(+, -, -)))|T0], Steps, Gen),
    claim_of(Steps, p/3, converted(same_answers, [mode(p(+, -, -))])),
    memberchk((p(_, _, _) :- concurrent(_, _, [])), Gen).

test(nondet_workers_answer_subset) :-
    prove([ (:- piglog_cost(pick/2, 40.0)), (:- piglog_cost(pick2/2, 40.0)),
            (q(L, A, B) :- pick(L, A), pick2(L, B)),
            (pick(L, X) :- member(X, L)),
            (pick2(L, X) :- member(X, L)) ], Steps, _),
    claim_of(Steps, q/3, converted(answer_subset, [])).

test(unproved_termination_if_terminating) :-
    prove([ (:- piglog_cost(up/3, 40.0)), (:- piglog_cost(wb/2, 40.0)),
            (r(N, A, B) :- up(0, N, A), wb(N, B)),
            (up(I, N, I) :- I >= N, !),
            (up(I, N, R) :- I1 is I + 1, up(I1, N, R)),
            (wb(N, M) :- M is N * 2) ], Steps, _),
    claim_of(Steps, r/3, converted(same_answers_if_terminating, [])).

test(declared_termination_is_an_assumption) :-
    prove([ (:- piglog_cost(up/3, 40.0)), (:- piglog_cost(wb/2, 40.0)),
            (:- piglog_terminates(up/3)),
            (r(N, A, B) :- up(0, N, A), wb(N, B)),
            (up(I, N, I) :- I >= N, !),
            (up(I, N, R) :- I1 is I + 1, up(I1, N, R)),
            (wb(N, M) :- M is N * 2) ], Steps, _),
    claim_of(Steps, r/3, converted(same_answers, [declared_terminates(up/3)])).

test(fib_guards_exclusive_and_integer_descent) :-
    prove([ (:- piglog_cost(fib/2, 40.0)), (:- piglog_cost(wb/2, 40.0)),
            (s(N, A, B) :- fib(N, A), wb(N, B)),
            fib(0, 0), fib(1, 1),
            (fib(N, F) :- N > 1, N1 is N - 1, N2 is N - 2,
                          fib(N1, F1), fib(N2, F2), F is F1 + F2),
            (wb(N, M) :- M is N * 2) ], Steps, _),
    claim_of(Steps, s/3, converted(same_answers, [])).

test(structural_recursion_terminates) :-
    prove([ (:- piglog_cost(len/2, 40.0)), (:- piglog_cost(tot/2, 40.0)),
            (u(L, A, B) :- len(L, A), tot(L, B)),
            len([], 0),
            (len([_|T], N) :- len(T, N0), N is N0 + 1),
            tot([], 0),
            (tot([X|T], S) :- tot(T, S0), S is S0 + X) ], Steps, _),
    claim_of(Steps, u/3, converted(same_answers, [])).

test(impure_worker_is_reverted) :-
    prove([ (:- piglog_cost(loud/2, 40.0)), (:- piglog_cost(wb/2, 40.0)),
            (v(X, A, B) :- loud(X, A), wb(X, B)),
            (loud(X, X) :- writeln(X)),
            (wb(N, N)) ], Steps, Gen),
    claim_of(Steps, v/3, Claim),
    (   Claim = reverted(not_pure)
    ->  memberchk((v(_, _, _) :- loud(_, _), wb(_, _)), Gen)
    ;   Claim == unchanged
    ).

test(unknown_predicate_is_not_pure) :-
    program_context([], Ctx),
    clause_claim(Ctx, (p(X, A, B) :- ext(X, A), ext(X, B)),
                 (p(X, A, B) :- concurrent(2, [ext(X, A), ext(X, B)], [])),
                 refused(not_pure)).

test(shared_unbound_variable_refused) :-
    program_context([ (w(X, X)) ], Ctx),
    clause_claim(Ctx, (p(A, C) :- w(A, B), w(B, C)),
                 (p(A, C) :- concurrent(2, [w(A, B), w(B, C)], [])),
                 refused(not_independent)).

test(dropped_goal_refused) :-
    program_context([ (w(X, X)) ], Ctx),
    clause_claim(Ctx, (p(A, B, C) :- w(A, B), w(A, C), w(A, _)),
                 (p(A, B, C) :- (ground([A]) -> concurrent(2, [w(A, B), w(A, C)], [])
                                                ; w(A, B), w(A, C))),
                 refused(not_a_reordering)).

test(guard_else_must_match) :-
    program_context([ (w(X, X)) ], Ctx),
    clause_claim(Ctx, (p(A, B, C) :- w(A, B), w(A, C)),
                 (p(A, B, C) :- (ground([A]) -> concurrent(2, [w(A, B), w(A, C)], [])
                                                ; w(A, C), w(A, B))),
                 refused(guard_else_differs)).

test(reorder_past_a_producer_refused) :-
    % slow_b reads B, which mid produces: moving slow_b before mid is wrong.
    program_context([ (sa(X, Y) :- Y is X + 1), (mid(X, Y) :- Y is X * 10),
                      (sb(B, C) :- C is B + 5) ], Ctx),
    clause_claim(Ctx, (p(X, A, C) :- sa(X, A), mid(X, B), sb(B, C)),
                 (p(X, A, C) :- (ground([X]) -> concurrent(2, [sa(X, A), sb(B, C)], [])
                                                ; sa(X, A), sb(B, C)), mid(X, B)),
                 refused(reorder_not_independent)).

test(reorder_past_independent_goal_accepted) :-
    program_context([ (:- piglog_mode(p(+, -, -, -))),
                      (sa(X, Y) :- Y is X + 1), (mid(X, Y) :- Y is X * 10),
                      (sb(B, C) :- C is B + 5) ], Ctx),
    clause_claim(Ctx, (p(X, A, B, C) :- sa(X, A), mid(X, B), sb(X, C)),
                 (p(X, A, B, C) :- concurrent(2, [sa(X, A), sb(X, C)], []), mid(X, B)),
                 converted(same_answers, [mode(p(+, -, -, -))])).

test(concurrent_maplist_refused) :-
    program_context([ (w(X, X)) ], Ctx),
    clause_claim(Ctx, (p(L) :- maplist(w, L, _)),
                 (p(L) :- concurrent_maplist(w, L, _)),
                 refused(concurrent_maplist_unsupported)).

test(cut_makes_clauses_exclusive) :-
    program_context([ (m(X, Y, X) :- X >= Y, !), (m(_, Y, Y)) ], Ctx),
    goal_facts(Ctx, m(A, B, _), [A, B], facts(det, yes, []), _).

test(overlapping_clauses_nondet) :-
    program_context([ (c(X, small) :- X < 10), (c(X, even) :- 0 is X mod 2) ], Ctx),
    goal_facts(Ctx, c(A, _), [A], facts(nondet, yes, []), _).

test(disjoint_intervals_det) :-
    program_context([ (sg(X, neg) :- X < 0), (sg(0, zero)), (sg(X, pos) :- X > 0) ], Ctx),
    goal_facts(Ctx, sg(A, _), [A], facts(det, yes, []), _).

test(unbound_call_not_det) :-
    program_context([ (sg(X, neg) :- X < 0), (sg(0, zero)), (sg(X, pos) :- X > 0) ], Ctx),
    goal_facts(Ctx, sg(_, _), [], facts(nondet, unknown, []), _).

test(left_recursion_not_terminating) :-
    program_context([ (anc(X, Y) :- par(X, Y)), (anc(X, Y) :- anc(X, Z), par(Z, Y)),
                      par(a, b), par(b, c) ], Ctx),
    goal_facts(Ctx, anc(A, _), [A], facts(_, unknown, []), _).

test(between_needs_a_finite_bound) :-
    program_context([], Ctx),
    goal_facts(Ctx, between(1, 10, _), [], facts(nondet, yes, []), _),
    goal_facts(Ctx, between(1, H, _), [H], facts(nondet, unknown, []), _).

test(maplist_with_ground_list) :-
    program_context([ (dbl(X, Y) :- Y is 2 * X) ], Ctx),
    goal_facts(Ctx, maplist(dbl, L, M), [L], facts(det, yes, []), Out),
    term_variables(M, MV), forall(member(V, MV), ( member(W, Out), W == V )).

test(proof_roundtrip_files, [setup(reset), cleanup(reset)]) :-
    tmp_file_stream(text, Src, S0), close(S0),
    setup_call_cleanup(open(Src, write, S),
        forall(member(T, [ (:- piglog_cost(wa/2, 40.0)), (:- piglog_cost(wb/2, 40.0)),
                           (p(X, A, B) :- wa(X, A), wb(X, B)),
                           (wa(L, S1) :- sum_list(L, S1)),
                           (wb(L, N) :- length(L, N)) ]),
               portray_clause(S, T)),
        close(S)),
    atom_concat(Src, '_out.pl', Out),
    atom_concat(Out, '.proof', Proof),
    piglog_write_proved(file(Src), Out, [auto_time(false)]),
    piglog_proof_check(Src, Out, Proof),
    read_terms_file(Out, GT), read_terms_file(Proof, PT0),
    % A changed claim is rejected.
    PT0 = [H|Steps0],
    once(select(clause(I, p/3, converted(same_answers, As)), Steps0,
                clause(I, p/3, converted(answer_subset, As)), Steps1)),
    read_terms_file(Src, ST),
    \+ proof_check_terms(ST, GT, [H|Steps1]),
    % A missing step is rejected.
    Steps0 = [_|Short],
    \+ proof_check_terms(ST, GT, [H|Short]),
    % A changed program is rejected.
    once(select((p(X2, A2, B2) :- _), GT,
                (p(X2, A2, B2) :- concurrent(2, [wa(X2, A2), wb(X2, A2)], [])), GT2)),
    \+ proof_check_terms(ST, GT2, PT0),
    maplist(delete_file, [Src, Out, Proof]).

:- end_tests(proof).
