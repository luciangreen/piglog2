%% piglog2_proof.pl
%% Equivalence proofs for Piglog 2 conversions.
%%
%% This module is the proof checker. It does not use the analyser, the
%% estimator or the transformer: it reads the source program and the
%% generated program and derives, by its own rules (docs/proof_rules.md),
%% what each converted clause is equivalent to. A proof file records those
%% claims; checking a proof re-derives every claim and requires it to be
%% exactly the one recorded.
%%
%% Claims, strongest first (all of them for calls where no grouped goal
%% raises an exception):
%%
%%   same_answers                 the converted clause has exactly the same
%%                                answers, in the same order, and fails or
%%                                succeeds exactly when the source does;
%%   same_answers_if_terminating  the same, whenever both versions terminate;
%%   answer_subset                every answer of the converted clause is an
%%                                answer of the source clause (it may have
%%                                fewer, because concurrent/3 commits to the
%%                                first answer of each grouped goal).
%%
%% A conversion that is not independent or not pure has no claim: it is
%% refused, and the producer keeps the source clause.

:- module(piglog2_proof, [
    derive_proof/4,          % +SrcTerms, +GenTerms, -ProofTerms, -FinalGenTerms
    proof_check_terms/3,     % +SrcTerms, +GenTerms, +ProofTerms
    proof_check_files/3,     % +SourceFile, +GeneratedFile, +ProofFile
    read_terms_file/2,       % +File, -Terms
    clause_claim/4,          % +Ctx, +SrcClause, +GenClause, -Claim
    program_context/2,       % +SrcTerms, -Ctx
    goal_facts/5             % +Ctx, +Goal, +Ground, -Facts, -GroundOut
]).

:- use_module(library(lists)).
:- use_module(library(apply)).
:- use_module(library(ordsets)).

%% ─── Program context ──────────────────────────────────────────────────────────

%% program_context(+SrcTerms, -Ctx)
%% Ctx = ctx(Clauses, Modes, Dets, Terms): the source clauses and the
%% declarations that the proof may assume (each use is recorded).
program_context(Terms, ctx(Clauses, Modes, Dets, Terms2)) :-
    source_clauses(Terms, Clauses),
    findall(D, (member((:- G), Terms), directive_decl(G, D)), Ds),
    findall(PI-Ms, member(mode(PI, Ms), Ds), Modes),
    findall(PI, member(det(PI), Ds), Dets),
    findall(PI, member(terminates(PI), Ds), Terms2).

directive_decl((A, B), D) :- !, ( directive_decl(A, D) ; directive_decl(B, D) ).
directive_decl(piglog_mode(Spec), mode(N/A, Ms)) :-
    callable(Spec), functor(Spec, N, A), Spec =.. [_|Ms].
directive_decl(piglog_deterministic(X), det(PI)) :- pi_member(X, PI).
directive_decl(piglog_terminates(X), terminates(PI)) :- pi_member(X, PI).

pi_member(X, _) :- var(X), !, fail.
pi_member([H|T], PI) :- !, ( pi_member(H, PI) ; pi_member(T, PI) ).
pi_member((A, B), PI) :- !, ( pi_member(A, PI) ; pi_member(B, PI) ).
pi_member(_:X, PI) :- !, pi_member(X, PI).
pi_member(N/A, N/A) :- atom(N), integer(A).

source_clauses(Terms, Clauses) :-
    findall(C, ( member(T, Terms), T \= (:- _), T \= (?- _),
                 T \= end_of_file, normal_clause(T, C) ), Clauses).

normal_clause(_:C, N) :- !, normal_clause(C, N).
normal_clause((H :- B), (H :- B)) :- !.
normal_clause((_ --> _), _) :- !, fail.
normal_clause(H, (H :- true)) :- callable(H).

ctx_clauses(ctx(Cs, _, _, _), Cs).

pred_clauses(Ctx, N/A, Clauses) :-
    ctx_clauses(Ctx, All),
    functor(H, N, A),
    findall((H :- B), member((H :- B), All), Clauses).

user_defined(Ctx, N/A) :-
    ctx_clauses(Ctx, All),
    functor(H, N, A),
    memberchk((H :- _), All).

%% ─── Built-ins the rules know ───────────────────────────────────────────────

%% bt(Name, Arity, Req, Out, Det)
%% With the arguments at positions Req ground, the built-in terminates,
%% has the determinism Det (det = at most one answer), and on success the
%% arguments at positions Out are ground. All of them are pure.
bt(is, 2, [2], [1], det).
bt(=:=, 2, [1,2], [], det).
bt(=\=, 2, [1,2], [], det).
bt(<, 2, [1,2], [], det).
bt(>, 2, [1,2], [], det).
bt(=<, 2, [1,2], [], det).
bt(>=, 2, [1,2], [], det).
bt(==, 2, [], [], det).
bt(\==, 2, [], [], det).
bt(\=, 2, [], [], det).
bt(@<, 2, [], [], det).
bt(@>, 2, [], [], det).
bt(@=<, 2, [], [], det).
bt(@>=, 2, [], [], det).
bt(compare, 3, [], [1], det).
bt(true, 0, [], [], det).
bt(fail, 0, [], [], det).
bt(false, 0, [], [], det).
bt(var, 1, [], [], det).
bt(nonvar, 1, [], [], det).
bt(ground, 1, [], [], det).
bt(atom, 1, [], [], det).
bt(number, 1, [], [], det).
bt(integer, 1, [], [], det).
bt(float, 1, [], [], det).
bt(atomic, 1, [], [], det).
bt(compound, 1, [], [], det).
bt(callable, 1, [], [], det).
bt(is_list, 1, [], [], det).
bt(string, 1, [], [], det).
bt(length, 2, [1], [2], det).
bt(append, 3, [1,2], [3], det).
bt(append, 3, [1], [], nondet).
bt(member, 2, [2], [1], nondet).
bt(memberchk, 2, [2], [1], det).
bt(nth0, 3, [1,2], [3], det).
bt(nth1, 3, [1,2], [3], det).
bt(nth0, 3, [2], [1,3], nondet).
bt(nth1, 3, [2], [1,3], nondet).
bt(reverse, 2, [1], [2], det).
bt(msort, 2, [1], [2], det).
bt(sort, 2, [1], [2], det).
bt(sort, 4, [1,2,3], [4], det).
bt(sum_list, 2, [1], [2], det).
bt(sumlist, 2, [1], [2], det).
bt(max_list, 2, [1], [2], det).
bt(min_list, 2, [1], [2], det).
bt(max_member, 2, [2], [1], det).
bt(min_member, 2, [2], [1], det).
bt(last, 2, [1], [2], det).
bt(list_to_set, 2, [1], [2], det).
bt(numlist, 3, [1,2], [3], det).
bt(succ, 2, [1], [2], det).
bt(succ, 2, [2], [1], det).
bt(plus, 3, [1,2], [3], det).
bt(atom_length, 2, [1], [2], det).
bt(string_length, 2, [1], [2], det).
bt(atom_codes, 2, [1], [2], det).
bt(atom_codes, 2, [2], [1], det).
bt(atom_chars, 2, [1], [2], det).
bt(atom_chars, 2, [2], [1], det).
bt(number_codes, 2, [1], [2], det).
bt(atom_number, 2, [1], [2], det).
bt(atom_string, 2, [1], [2], det).
bt(string_chars, 2, [1], [2], det).
bt(string_codes, 2, [1], [2], det).
bt(string_to_atom, 2, [1], [2], det).
bt(number_string, 2, [2], [1], det).
bt(upcase_atom, 2, [1], [2], det).
bt(downcase_atom, 2, [1], [2], det).
bt(string_upper, 2, [1], [2], det).
bt(string_lower, 2, [1], [2], det).
bt(atom_concat, 3, [1,2], [3], det).
bt(string_concat, 3, [1,2], [3], det).
bt(atomic_list_concat, 2, [1], [2], det).
bt(atomic_list_concat, 3, [1,2], [3], det).
bt(sub_atom, 5, [1], [2,3,4,5], nondet).
bt(functor, 3, [1], [2,3], det).
bt(arg, 3, [1,2], [3], det).
bt(=.., 2, [1], [2], det).
bt(copy_term, 2, [1], [2], det).

%% ─── Purity ───────────────────────────────────────────────────────────────────

%% pure_goal(+Ctx, +Goal)
%% Goal has no side effect: it reads and writes no state outside its
%% arguments (no I/O, assert, global variables, flags or threads), so its
%% answers depend only on its arguments.
pure_goal(Ctx, G) :- pure_goal(Ctx, G, []).

pure_goal(_, G, _) :- var(G), !, fail.
pure_goal(Ctx, _:G, V) :- !, pure_goal(Ctx, G, V).
pure_goal(Ctx, (A, B), V) :- !, pure_goal(Ctx, A, V), pure_goal(Ctx, B, V).
pure_goal(Ctx, (A ; B), V) :- !, pure_goal(Ctx, A, V), pure_goal(Ctx, B, V).
pure_goal(Ctx, (A -> B), V) :- !, pure_goal(Ctx, A, V), pure_goal(Ctx, B, V).
pure_goal(Ctx, (A *-> B), V) :- !, pure_goal(Ctx, A, V), pure_goal(Ctx, B, V).
pure_goal(Ctx, \+ A, V) :- !, pure_goal(Ctx, A, V).
pure_goal(Ctx, call(A), V) :- !, pure_goal(Ctx, A, V).
pure_goal(Ctx, once(A), V) :- !, pure_goal(Ctx, A, V).
pure_goal(Ctx, ignore(A), V) :- !, pure_goal(Ctx, A, V).
pure_goal(Ctx, forall(A, B), V) :- !, pure_goal(Ctx, A, V), pure_goal(Ctx, B, V).
pure_goal(Ctx, findall(_, A, _), V) :- !, pure_goal(Ctx, A, V).
pure_goal(Ctx, findall(_, A, _, _), V) :- !, pure_goal(Ctx, A, V).
pure_goal(Ctx, aggregate_all(_, A, _), V) :- !, pure_goal(Ctx, A, V).
pure_goal(_, !, _) :- !.
pure_goal(Ctx, G, V) :-
    maplist_call(G, P, Lists), !,
    length(Lists, N),
    closure_goal(P, N, Call, _),
    pure_goal(Ctx, Call, V).
pure_goal(Ctx, G, V) :-
    callable(G),
    functor(G, Name, Arity),
    (   user_defined(Ctx, Name/Arity)
    ->  (   memberchk(Name/Arity, V)
        ->  true
        ;   pred_clauses(Ctx, Name/Arity, Cs),
            forall(member((_ :- B), Cs), pure_goal(Ctx, B, [Name/Arity|V]))
        )
    ;   bt(Name, Arity, _, _, _)
    ->  true
    ;   Name/Arity == between/3
    ).

maplist_call(G, P, Lists) :-
    compound(G), G =.. [maplist, P|Lists],
    Lists \== [], length(Lists, N), N =< 4, nonvar(P).

closure_goal(P, N, Call, Extra) :-
    length(Extra, N),
    P =.. L0, append(L0, Extra, L1), Call =.. L1.

%% ─── Facts about a goal: determinism, termination, ground outputs ──────────

%% goal_facts(+Ctx, +Goal, +Ground, -Facts, -GroundOut)
%%
%% Ground is a list of variables known to be ground before Goal runs.
%% Facts = facts(Det, Halts, Assumptions):
%%   Det   = det when Goal has at most one answer, else nondet;
%%   Halts = yes when the whole search of Goal is finite (it terminates on
%%           backtracking too), else unknown;
%%   Assumptions: the declarations the two facts rest on.
%% GroundOut: the variables ground after Goal succeeds.
goal_facts(Ctx, G, Gr, F, Out) :-
    goal_facts(Ctx, G, Gr, [], F, Out).

goal_facts(_, G, Gr, _, facts(nondet, unknown, []), Gr) :- var(G), !.
goal_facts(Ctx, _:G, Gr, S, F, Out) :- !, goal_facts(Ctx, G, Gr, S, F, Out).
goal_facts(Ctx, (A, B), Gr, S, F, Out) :- !,
    goal_facts(Ctx, A, Gr, S, FA, G1),
    goal_facts(Ctx, B, G1, S, FB, Out),
    facts_and(FA, FB, F).
goal_facts(Ctx, (C -> T ; E), Gr, S, F, Out) :- !,
    goal_facts(Ctx, C, Gr, S, facts(_, HC, AC), G1),
    goal_facts(Ctx, T, G1, S, FT, GT),
    goal_facts(Ctx, E, Gr, S, FE, GE),
    facts_or_det(FT, FE, F0),
    facts_and(facts(det, HC, AC), F0, F),
    vars_intersection(GT, GE, Out).
goal_facts(Ctx, (C *-> T ; E), Gr, S, F, Out) :- !,
    goal_facts(Ctx, C, Gr, S, FC, G1),
    goal_facts(Ctx, T, G1, S, FT, GT),
    goal_facts(Ctx, E, Gr, S, FE, GE),
    facts_and(FC, FT, F1),
    facts_or_det(F1, FE, F),
    vars_intersection(GT, GE, Out).
goal_facts(Ctx, (A ; B), Gr, S, facts(nondet, H, As), Out) :- !,
    goal_facts(Ctx, A, Gr, S, facts(_, HA, AA), GA),
    goal_facts(Ctx, B, Gr, S, facts(_, HB, AB), GB),
    halts_and(HA, HB, H),
    union(AA, AB, As0), sort(As0, As),
    vars_intersection(GA, GB, Out).
goal_facts(Ctx, (C -> T), Gr, S, F, Out) :- !,
    goal_facts(Ctx, (C -> T ; fail), Gr, S, F, Out).
goal_facts(Ctx, \+ A, Gr, S, facts(det, H, As), Gr) :- !,
    goal_facts(Ctx, A, Gr, S, facts(_, H, As), _).
goal_facts(Ctx, call(A), Gr, S, F, Out) :- !, goal_facts(Ctx, A, Gr, S, F, Out).
goal_facts(Ctx, once(A), Gr, S, facts(det, H, As), Out) :- !,
    goal_facts(Ctx, A, Gr, S, facts(_, H, As), Out).
goal_facts(Ctx, ignore(A), Gr, S, facts(det, H, As), Gr) :- !,
    goal_facts(Ctx, A, Gr, S, facts(_, H, As), _).
goal_facts(Ctx, forall(C, A), Gr, S, facts(det, H, As), Gr) :- !,
    goal_facts(Ctx, (C, \+ A), Gr, S, facts(_, H, As), _).
goal_facts(Ctx, findall(T, A, L), Gr, S, facts(det, H, As), Out) :- !,
    goal_facts(Ctx, A, Gr, S, facts(_, H, As), GA),
    (   term_variables(T, TV), vars_subset(TV, GA)
    ->  term_variables(L, LV), vars_union(Gr, LV, Out)
    ;   Out = Gr
    ).
goal_facts(Ctx, aggregate_all(Spec, A, R), Gr, S, facts(det, H, As), Out) :- !,
    goal_facts(Ctx, A, Gr, S, facts(_, H, As), GA),
    (   aggregate_template(Spec, T), term_variables(T, TV), vars_subset(TV, GA)
    ->  term_variables(R, RV), vars_union(Gr, RV, Out)
    ;   Out = Gr
    ).
goal_facts(_, !, Gr, _, facts(det, yes, []), Gr) :- !.
goal_facts(_, (A = B), Gr, _, facts(det, yes, []), Out) :- !,
    term_variables(A, AV), term_variables(B, BV),
    (   vars_subset(AV, Gr) -> vars_union(Gr, BV, Out)
    ;   vars_subset(BV, Gr) -> vars_union(Gr, AV, Out)
    ;   Out = Gr
    ).
%% between(L, H, X) terminates only for a finite H: H must be a number in
%% the source (a ground variable could be bound to inf).
goal_facts(_, between(L, H, X), Gr, _, F, Out) :- !,
    term_variables(L, LV),
    (   number(H), vars_subset(LV, Gr)
    ->  F = facts(nondet, yes, []), term_variables(X, XV), vars_union(Gr, XV, Out)
    ;   F = facts(nondet, unknown, []), Out = Gr
    ).
goal_facts(Ctx, G, Gr, S, F, Out) :-
    maplist_call(G, P, Lists), !,
    maplist_facts(Ctx, P, Lists, Gr, S, F, Out).
goal_facts(Ctx, G, Gr, S, F, Out) :-
    callable(G),
    functor(G, Name, Arity),
    user_defined(Ctx, Name/Arity), !,
    call_pattern(G, Gr, Pat),
    pred_facts(Ctx, Name/Arity, Pat, S, facts(D0, H0, A0), OutPos),
    declared(Ctx, Name/Arity, D0, H0, A0, F),
    G =.. [_|Args],
    positions_vars(OutPos, Args, OV),
    vars_union(Gr, OV, Out).
goal_facts(_, G, Gr, _, F, Out) :-
    callable(G),
    functor(G, Name, Arity),
    G =.. [_|Args],
    findall(bt(Req, O, D),
            ( bt(Name, Arity, Req, O, D), positions_ground(Req, Args, Gr) ),
            Matches),
    Matches \== [], !,
    best_builtin(Matches, D, O),
    positions_vars(O, Args, OV),
    vars_union(Gr, OV, Out),
    F = facts(D, yes, []).
goal_facts(_, _, Gr, _, facts(nondet, unknown, []), Gr).

best_builtin(Matches, det, O) :- memberchk(bt(_, O, det), Matches), !.
best_builtin([bt(_, O, D)|_], D, O).

aggregate_template(count, true).
aggregate_template(count(T), T).
aggregate_template(sum(T), T).
aggregate_template(max(T), T).
aggregate_template(min(T), T).
aggregate_template(bag(T), T).
aggregate_template(set(T), T).

%% Declarations stand in for facts the rules cannot derive, and are recorded.
declared(Ctx, PI, D0, H0, A0, facts(D, H, As)) :-
    Ctx = ctx(_, _, Dets, Terms),
    (   D0 == nondet, memberchk(PI, Dets)
    ->  D = det, A1 = [declared_deterministic(PI)|A0]
    ;   D = D0, A1 = A0
    ),
    (   H0 \== yes, memberchk(PI, Terms)
    ->  H = yes, A2 = [declared_terminates(PI)|A1]
    ;   H = H0, A2 = A1
    ),
    sort(A2, As).

%% maplist(P, L1, ..., Ln): with P's own variables ground and L1 ground
%% (a proper list), it terminates when each call does, and is det when each
%% call is det. Each call is analysed once, for a representative element.
maplist_facts(Ctx, P, Lists, Gr, S, F, Out) :-
    term_variables(P, PV), vars_subset(PV, Gr), !,
    length(Lists, N),
    closure_goal(P, N, Call, Xs),
    ground_elems(Lists, Xs, Gr, GX),
    vars_union(Gr, GX, G0),
    goal_facts(Ctx, Call, G0, S, facts(D, H0, As), GC),
    Lists = [L1|_],
    term_variables(L1, L1V),
    (   vars_subset(L1V, Gr) -> H = H0, DM = D ; H = unknown, DM = nondet ),
    F = facts(DM, H, As),
    (   H == yes -> out_lists(Lists, Xs, GC, NewV), vars_union(Gr, NewV, Out)
    ;   Out = Gr
    ).
maplist_facts(_, _, _, Gr, _, facts(nondet, unknown, []), Gr).

%% The element of a ground list is ground.
ground_elems([], [], _, []).
ground_elems([L|Ls], [X|Xs], Gr, Out) :-
    ground_elems(Ls, Xs, Gr, Rest),
    term_variables(L, LV),
    ( vars_subset(LV, Gr) -> Out = [X|Rest] ; Out = Rest ).

%% A list whose every element is ground after the calls is ground.
out_lists([], [], _, []).
out_lists([L|Ls], [X|Xs], GC, Out) :-
    out_lists(Ls, Xs, GC, Rest),
    (   var_in(X, GC) -> term_variables(L, LV), vars_union(LV, Rest, Out)
    ;   Out = Rest
    ).

facts_and(facts(D1, H1, A1), facts(D2, H2, A2), facts(D, H, A)) :-
    ( D1 == det, D2 == det -> D = det ; D = nondet ),
    halts_and(H1, H2, H),
    union(A1, A2, A0), sort(A0, A).

facts_or_det(facts(D1, H1, A1), facts(D2, H2, A2), facts(D, H, A)) :-
    ( D1 == det, D2 == det -> D = det ; D = nondet ),
    halts_and(H1, H2, H),
    union(A1, A2, A0), sort(A0, A).

halts_and(yes, yes, yes) :- !.
halts_and(_, _, unknown).

%% ─── Facts about a predicate ─────────────────────────────────────────────────

%% call_pattern(+Goal, +Ground, -Pat): positions of Goal's ground arguments.
call_pattern(G, Gr, Pat) :-
    G =.. [_|Args],
    findall(I, ( nth1(I, Args, A), term_variables(A, AV), vars_subset(AV, Gr) ), Pat).

%% pred_facts(+Ctx, +PI, +Pat, +Stack, -Facts, -OutPositions)
%%
%% Facts for every call of PI whose arguments at Pat are ground. Stack holds
%% the hypotheses for predicates being analysed (for recursion):
%% hyp(PI, Pat, Det, Out). A recursive call whose pattern includes Pat may use
%% the hypothesis: it is an instance of the property being proved, and the
%% property is proved by induction on the height of the derivation (for Det
%% and Out) and on the measure (for termination, see terminating_recursion).
pred_facts(_, PI, Pat, S, F, Out) :-
    member(hyp(PI, HPat, D, HOut), S),
    ord_subset(HPat, Pat), !,
    F = facts(D, rec(PI, HPat), []),
    Out = HOut.
pred_facts(_, PI, _, S, facts(nondet, unknown, []), []) :-
    memberchk(hyp(PI, _, _, _), S), !.
pred_facts(Ctx, PI, Pat, S, F, Out) :-
    PI = _/A,
    numlist(1, A, All0), ( A =:= 0 -> All = [] ; All = All0 ),
    fix_pred(Ctx, PI, Pat, S, det, All, F, Out).

fix_pred(Ctx, PI, Pat, S, D0, O0, F, Out) :-
    pred_clauses(Ctx, PI, Cs),
    S1 = [hyp(PI, Pat, D0, O0)|S],
    maplist(clause_facts(Ctx, PI, Pat, S1), Cs, CFs),
    combine_clauses(Ctx, PI, Pat, Cs, CFs, D1, H1, As1, O1),
    (   D1 == D0, O1 == O0
    ->  F = facts(D1, H1, As1), Out = O1
    ;   ord_intersection(O0, O1, O2),
        ( D1 == nondet -> D2 = nondet ; D2 = D0 ),
        fix_pred(Ctx, PI, Pat, S, D2, O2, F, Out)
    ).

%% clause_facts(..., +Clause, -cf(Det, Halts, Assumptions, Out, RecCalls))
clause_facts(Ctx, PI, Pat, S, (H :- B), cf(D, Hs, As, Out, Recs)) :-
    H =.. [_|HArgs],
    positions_vars(Pat, HArgs, G0),
    flatten_goals(B, Goals),
    walk(Goals, Ctx, PI, S, G0, [], det, yes, [], Recs, D, Hs, As, GEnd),
    head_out(HArgs, 1, GEnd, Out).

head_out([], _, _, []).
head_out([A|As], I, Gr, Out) :-
    I1 is I + 1,
    head_out(As, I1, Gr, Rest),
    term_variables(A, AV),
    ( vars_subset(AV, Gr) -> Out = [I|Rest] ; Out = Rest ).

%% walk(+Goals, ..., +Prev, ...): Prev are the goals before, in order.
%% A top-level cut makes the clause det so far: it removes the alternatives
%% of the goals before it.
walk([], _, _, _, Gr, _, D, H, A, [], D, H, A, Gr).
walk([G|Gs], Ctx, PI, S, Gr, Prev, D0, H0, A0, Recs, D, H, A, GEnd) :-
    (   G == !
    ->  D1 = det, H1 = H0, A1 = A0, Gr1 = Gr, Rec = []
    ;   goal_facts(Ctx, G, Gr, S, facts(DG, HG, AG), Gr1),
        (   HG = rec(PI, _)
        ->  Rec = [rec(G, Prev)], H1 = H0
        ;   HG = rec(_, _)
        ->  Rec = [], H1 = unknown          % mutual recursion: not handled
        ;   Rec = [], halts_and(H0, HG, H1)
        ),
        ( D0 == det, DG == det -> D1 = det ; D1 = nondet ),
        union(A0, AG, A2), sort(A2, A1)
    ),
    append(Prev, [G], Prev1),
    walk(Gs, Ctx, PI, S, Gr1, Prev1, D1, H1, A1, Recs0, D, H, A, GEnd),
    append(Rec, Recs0, Recs).

%% combine_clauses: determinism needs the clauses to be mutually exclusive
%% for calls matching Pat; termination needs every clause to terminate and
%% every recursive call to decrease one measure.
combine_clauses(Ctx, PI, Pat, Cs, CFs, D, H, As, Out) :-
    findall(O, member(cf(_, _, _, O, _), CFs), Os),
    ( Os = [] -> Out = [] ; intersect_all(Os, Out) ),
    findall(A, ( member(cf(_, _, As0, _, _), CFs), member(A, As0) ), As1),
    sort(As1, As),
    (   forall(member(cf(DC, _, _, _, _), CFs), DC == det),
        clauses_exclusive(Cs, Pat)
    ->  D = det
    ;   D = nondet
    ),
    (   forall(member(cf(_, HC, _, _, _), CFs), HC == yes),
        rec_calls(CFs, Cs, RCs),
        terminating_recursion(Ctx, PI, Pat, RCs)
    ->  H = yes
    ;   H = unknown
    ).

%% Each recursive call paired with its clause (no findall: the call and the
%% clause must keep their shared variables).
rec_calls([], [], []).
rec_calls([cf(_, _, _, _, Rs)|CFs], [C|Cs], RCs) :-
    rec_calls(CFs, Cs, RCs0),
    pair_with(Rs, C, P),
    append(P, RCs0, RCs).

pair_with([], _, []).
pair_with([R|Rs], C, [R-C|Ps]) :- pair_with(Rs, C, Ps).

intersect_all([O], O) :- !.
intersect_all([O|Os], R) :- intersect_all(Os, R0), ord_intersection(O, R0, R).

%% terminating_recursion(+Ctx, +PI, +Pat, +RecCalls)
%% Every recursive call decreases the argument at one position K of Pat:
%% structurally (a proper subterm of the head argument) or as an integer
%% (M is N - C with C >= 1, after a guard N > L or N >= L, or succ(M, N)).
terminating_recursion(_, _, _, []) :- !.
terminating_recursion(_, _, Pat, RCs) :-
    member(K, Pat),
    forall(member(rec(G, Prev)-(H :- _), RCs), decreases(K, G, Prev, H)), !.

decreases(K, G, Prev, H) :-
    arg(K, H, HA), arg(K, G, RA),
    (   nonvar(HA), proper_subterm(RA, HA)
    ->  true
    ;   var(HA), var(RA), integer_descent(RA, HA, Prev)
    ).

proper_subterm(S, T) :-
    compound(T), T =.. [_|As], member(A, As),
    ( S == A -> true ; proper_subterm(S, A) ).

integer_descent(M, N, Prev) :-
    member(G, Prev),
    (   G = (M1 is E), M1 == M, minus_const(E, N), !
    ;   G = succ(M1, N1), M1 == M, N1 == N, !
    ),
    (   G = succ(_, _) -> true
    ;   member(Gd, Prev), lower_guard(Gd, N), !
    ).

minus_const(E, N) :- E = (X - C), X == N, integer(C), C >= 1.
minus_const(E, N) :- E = (X + C), X == N, integer(C), C =< -1.
minus_const(E, N) :- E = (C + X), X == N, integer(C), C =< -1.

lower_guard(X > L, N) :- X == N, number(L).
lower_guard(X >= L, N) :- X == N, number(L).
lower_guard(L < X, N) :- X == N, number(L).
lower_guard(L =< X, N) :- X == N, number(L).

%% clauses_exclusive(+Clauses, +Pat)
%% For calls with the arguments at Pat ground, at most one clause gives
%% answers: for every pair i < j, clause i has a top-level cut (if it gives
%% an answer, clause j is never tried), or the heads differ at a ground
%% position, or their guards on that position cannot both hold.
clauses_exclusive(Cs, Pat) :-
    forall(( nth1(I, Cs, Ci), nth1(J, Cs, Cj), I < J ),
           clause_pair_exclusive(Ci, Cj, Pat)).

clause_pair_exclusive((_ :- B), _, _) :-
    flatten_goals(B, Gs), member(G, Gs), G == !, !.
clause_pair_exclusive(Ci, Cj, Pat) :-
    member(K, Pat),
    copy_term(Ci, (Hi :- Bi)), copy_term(Cj, (Hj :- Bj)),
    arg(K, Hi, Ai), arg(K, Hj, Aj),
    (   nonvar(Ai), nonvar(Aj), \+ Ai = Aj
    ->  true
    ;   arg_interval(Ai, Bi, Ii), arg_interval(Aj, Bj, Ij),
        intervals_disjoint(Ii, Ij)
    ), !.

%% arg_interval(+Arg, +Body, -Interval): a number, or a variable restricted
%% by the leading comparisons of the body with number literals.
arg_interval(A, _, iv(A, closed, A, closed)) :- number(A), !.
arg_interval(A, B, I) :-
    var(A),
    flatten_goals(B, Gs),
    leading_guards(Gs, A, iv(inf, open, inf, open), I),
    I \== iv(inf, open, inf, open).

leading_guards([G|Gs], A, I0, I) :-
    guard_bound(G, A, B), !,
    tighten(I0, B, I1),
    leading_guards(Gs, A, I1, I).
leading_guards(_, _, I, I).

guard_bound(X > L, A, low(L, open)) :- X == A, number(L).
guard_bound(X >= L, A, low(L, closed)) :- X == A, number(L).
guard_bound(X < L, A, high(L, open)) :- X == A, number(L).
guard_bound(X =< L, A, high(L, closed)) :- X == A, number(L).
guard_bound(L < X, A, low(L, open)) :- X == A, number(L).
guard_bound(L =< X, A, low(L, closed)) :- X == A, number(L).
guard_bound(L > X, A, high(L, open)) :- X == A, number(L).
guard_bound(L >= X, A, high(L, closed)) :- X == A, number(L).
guard_bound(X =:= L, A, eq(L)) :- X == A, number(L).

tighten(iv(_, _, H, HC), low(L, C), iv(L, C, H, HC)).
tighten(iv(L, LC, _, _), high(H, C), iv(L, LC, H, C)).
tighten(_, eq(V), iv(V, closed, V, closed)).

%% Two intervals are disjoint when one ends before the other starts.
intervals_disjoint(I, J) :- ends_before(I, J), !.
intervals_disjoint(I, J) :- ends_before(J, I).

ends_before(iv(_, _, H, HC), iv(L, LC, _, _)) :-
    H \== inf, L \== inf,
    (   H < L -> true
    ;   H =:= L, ( HC == open ; LC == open )
    ).

%% ─── Clause claims ────────────────────────────────────────────────────────────

%% clause_claim(+Ctx, +SrcClause, +GenClause, -Claim)
%%
%% Claim = unchanged when GenClause is a variant of SrcClause; otherwise
%% converted(Level, Assumptions), or refused(Reason).
clause_claim(_, Src, Gen, unchanged) :- Src =@= Gen, !.
clause_claim(Ctx, Src0, Gen0, Claim) :-
    copy_term(Src0, (HS :- BS)), copy_term(Gen0, (HG :- BG)),
    (   catch(claim_(Ctx, HS, BS, HG, BG, Claim0), refuse(R), Claim0 = refused(R))
    ->  Claim = Claim0
    ;   Claim = refused(no_rule)
    ).

claim_(Ctx, HS, BS, HG, BG, converted(Level, As)) :-
    flatten_goals(BS, LS),
    flatten_goals(BG, LG),
    group_position(LG, Prefix, Group, Suffix),
    Group = group(Gs, GuardVars),
    append([Prefix, Gs, Suffix], LSeq),
    (   source_order(HS, LS, HG, LSeq, SrcOrder) -> true ; throw(refuse(not_a_reordering)) ),
    length(Prefix, F),
    length(SrcPrefix, F), append(SrcPrefix, _, SrcOrder),
    (   SrcPrefix == Prefix -> true ; throw(refuse(prefix_changed)) ),
    head_ground(Ctx, HG, G00, ModeAs),
    walk_prefix(Ctx, Prefix, G00, G0),
    % Reordered goals (after the group start) must commute.
    inversions(LSeq, SrcOrder, F, Inv),
    maplist(swap_facts(Ctx, G0), Inv, SwapFacts),
    % The grouped goals: pure and independent at the group's start.
    term_variables(GuardVars, GV),
    vars_union(G0, GV, G1),
    (   maplist(pure_goal(Ctx), Gs) -> true ; throw(refuse(not_pure)) ),
    (   independent(Gs, G1) -> true ; throw(refuse(not_independent)) ),
    maplist(group_goal_facts(Ctx, G1), Gs, GroupFacts),
    append(SwapFacts, GroupFacts, AllFacts),
    level(AllFacts, Level, As0),
    append(ModeAs, As0, As1),
    sort(As1, As).

group_goal_facts(Ctx, G1, Goal, F) :- goal_facts(Ctx, Goal, G1, F, _).

swap_facts(Ctx, G0, A-B, F) :-
    (   pure_goal(Ctx, A), pure_goal(Ctx, B) -> true ; throw(refuse(reorder_not_pure)) ),
    term_variables(A, AV), term_variables(B, BV),
    vars_intersection(AV, BV, Shared),
    (   vars_subset(Shared, G0) -> true ; throw(refuse(reorder_not_independent)) ),
    goal_facts(Ctx, A, G0, FA, _),
    goal_facts(Ctx, B, G0, FB, _),
    facts_and(FA, FB, F).

level(Facts, Level, As) :-
    findall(A, ( member(facts(_, _, As0), Facts), member(A, As0) ), As1),
    sort(As1, As),
    (   forall(member(facts(D, _, _), Facts), D == det)
    ->  (   forall(member(facts(_, H, _), Facts), H == yes)
        ->  Level = same_answers
        ;   Level = same_answers_if_terminating
        )
    ;   Level = answer_subset
    ).

%% group_position(+Goals, -Prefix, -group(Gs, GuardVars), -Suffix)
%% Exactly one goal is a concurrent group, alone or under a groundness guard
%% whose else branch is the same goals in sequence.
group_position(LG, Prefix, Group, Suffix) :-
    findall(I, ( nth0(I, LG, G), group_goal(G, _) ), Is),
    (   Is = [I] -> true
    ;   Is = [] -> throw(refuse(no_group))
    ;   throw(refuse(several_groups))
    ),
    length(Prefix, I), append(Prefix, [G|Suffix], LG),
    group_goal(G, Group).

group_goal(concurrent(N, Gs, Opts), group(Gs, [])) :-
    integer(N), N >= 1, is_list(Gs), Opts == [].
group_goal((ground(V) -> C ; Seq), group(Gs, V)) :-
    group_goal(C, group(Gs, [])),
    flatten_goals(Seq, SeqGs),
    (   SeqGs == Gs -> true ; throw(refuse(guard_else_differs)) ).
group_goal(concurrent_maplist(_, _), _) :- throw(refuse(concurrent_maplist_unsupported)).
group_goal(concurrent_maplist(_, _, _), _) :- throw(refuse(concurrent_maplist_unsupported)).
group_goal(concurrent_maplist(_, _, _, _), _) :- throw(refuse(concurrent_maplist_unsupported)).

%% source_order(+HS, +LS, +HG, +LSeq, -SrcOrder)
%% SrcOrder is LSeq rearranged into the source clause's order, so that the
%% generated clause read in sequence is a reordering of the source clause.
%% Built goal by goal; each prefix must already be a variant.
source_order(HS, LS, HG, LSeq, SrcOrder) :-
    length(LS, N), length(LSeq, N),
    N =< 16,
    perm_match(LS, [], HS, HG, LSeq, [], SrcOrder),
    (HS :- LS) =@= (HG :- SrcOrder), !.

perm_match([], _, _, _, [], Acc, Order) :- reverse(Acc, Order).
perm_match([S|Ss], SDone, HS, HG, Pool, Acc, Order) :-
    append(SDone, [S], SDone1),
    select(G, Pool, Pool1),
    reverse([G|Acc], GDone1),
    t(HS, SDone1) =@= t(HG, GDone1),
    perm_match(Ss, SDone1, HS, HG, Pool1, [G|Acc], Order).

%% inversions(+LSeq, +SrcOrder, +F, -Pairs)
%% Pairs A-B with A before B in the source and B before A in LSeq, among
%% the goals from position F on.
inversions(LSeq, SrcOrder, F, Pairs) :-
    length(P1, F), append(P1, Rest, LSeq),
    length(P2, F), append(P2, SRest, SrcOrder),
    inv_pairs(SRest, Rest, Pairs).

% No findall: the pairs must be the clause's own goals.
inv_pairs([], _, []).
inv_pairs([A|As], Rest, Pairs) :-
    index_eq(A, Rest, JA),
    inv_after(As, A, JA, Rest, P1),
    inv_pairs(As, Rest, P2),
    append(P1, P2, Pairs).

inv_after([], _, _, _, []).
inv_after([B|Bs], A, JA, Rest, Pairs) :-
    inv_after(Bs, A, JA, Rest, P0),
    index_eq(B, Rest, JB),
    ( JB < JA -> Pairs = [A-B|P0] ; Pairs = P0 ).

index_eq(X, L, I) :- nth0(I, L, Y), Y == X, !.

head_ground(Ctx, H, G0, As) :-
    Ctx = ctx(_, Modes, _, _),
    functor(H, N, A),
    (   memberchk((N/A)-Ms, Modes)
    ->  H =.. [_|Args],
        mode_inputs(Ms, Args, G00),
        list_to_var_set(G00, G0),
        ( G0 == [] -> As = [] ; Spec =.. [N|Ms], As = [mode(Spec)] )
    ;   G0 = [], As = []
    ).

mode_inputs([], _, []).
mode_inputs([M|Ms], [A|As], Vs) :- !,
    mode_inputs(Ms, As, V0),
    (   M == (+) -> term_variables(A, AV), append(AV, V0, Vs) ; Vs = V0 ).
mode_inputs(_, [], []).

walk_prefix(_, [], G, G).
walk_prefix(Ctx, [P|Ps], G, Out) :-
    goal_facts(Ctx, P, G, _, G1),
    walk_prefix(Ctx, Ps, G1, Out).

%% independent(+Goals, +Ground): two goals share only ground variables.
independent(Gs, Gr) :-
    forall(( nth1(I, Gs, A), nth1(J, Gs, B), I < J ),
           ( term_variables(A, AV), term_variables(B, BV),
             vars_intersection(AV, BV, S), vars_subset(S, Gr) )).

%% ─── Proofs over whole programs ──────────────────────────────────────────────

%% derive_proof(+SrcTerms, +GenTerms, -ProofTerms, -FinalGenTerms)
%% Claims for every clause. A refused conversion is replaced by its source
%% clause, so the final program contains only conversions with a claim.
derive_proof(SrcTerms, GenTerms, [piglog_proof(1)|Proof], Final) :-
    program_context(SrcTerms, Ctx),
    pair_clauses(SrcTerms, GenTerms, Pairs),
    derive_pairs(Pairs, Ctx, 1, Proof, Repl),
    replace_clauses(GenTerms, Repl, Final).

derive_pairs([], _, _, [], []).
derive_pairs([S-G|Ps], Ctx, I, [clause(I, PI, Claim)|Proof], Repl) :-
    S = (H :- _), functor(H, N, A), PI = N/A,
    clause_claim(Ctx, S, G, Claim0),
    (   Claim0 = refused(R)
    ->  Claim = reverted(R), Repl = [I-S|Repl0]
    ;   Claim = Claim0, Repl = Repl0
    ),
    I1 is I + 1,
    derive_pairs(Ps, Ctx, I1, Proof, Repl0).

%% replace_clauses(+GenTerms, +Repl, -Final): the I-th clause (counted as
%% pair_clauses counts them) is replaced by the source clause Repl gives.
replace_clauses(Ts, Repl, Out) :- replace_clauses(Ts, 1, Repl, Out).

replace_clauses([], _, _, []).
replace_clauses([T|Ts], I, Repl, [T2|Out]) :-
    (   counted_clause(T)
    ->  ( memberchk(I-S, Repl) -> unfact(S, T2) ; T2 = T ),
        I1 is I + 1
    ;   T2 = T, I1 = I
    ),
    replace_clauses(Ts, I1, Repl, Out).

counted_clause(T) :-
    T \= (:- _), T \= (?- _), T \= end_of_file,
    normal_clause(T, C), \+ helper_clause(C).

unfact((H :- true), H) :- !.
unfact(C, C).

%% pair_clauses(+Src, +Gen, -Pairs): the clauses of both, in order.
pair_clauses(SrcTerms, GenTerms, Pairs) :-
    source_clauses(SrcTerms, SCs),
    source_clauses(GenTerms, GCs0),
    exclude(helper_clause, GCs0, GCs),
    (   same_length(SCs, GCs) -> true ; throw(piglog2_proof(clause_count_differs)) ),
    pairs_keys_values(Pairs, SCs, GCs),
    forall(member((HS :- _)-(HG :- _), Pairs),
           ( HS =@= HG -> true ; throw(piglog2_proof(head_differs(HS, HG))) )).

helper_clause((H :- _)) :- functor(H, N, _), sub_atom(N, 0, _, _, '$piglog2').

%% proof_check_terms(+SrcTerms, +GenTerms, +ProofTerms)
%% Re-derives every claim. Fails (with a message) unless the proof records
%% exactly the derived claims, every clause is covered, and no clause of the
%% generated program is a refused conversion.
proof_check_terms(SrcTerms, GenTerms, ProofTerms) :-
    (   ProofTerms = [piglog_proof(1)|Recorded] -> true
    ;   print_message(error, format("piglog2 proof: missing header", [])), fail
    ),
    program_context(SrcTerms, Ctx),
    pair_clauses(SrcTerms, GenTerms, Pairs),
    length(Pairs, N), length(Recorded, NR),
    (   N =:= NR -> true
    ;   print_message(error, format("piglog2 proof: ~w clauses, ~w proof steps", [N, NR])), fail
    ),
    check_pairs(Pairs, Ctx, 1, Recorded).

check_pairs([], _, _, []).
check_pairs([S-G|Ps], Ctx, I, [Step|Steps]) :-
    S = (H :- _), functor(H, Nm, A),
    clause_claim(Ctx, S, G, Claim),
    (   Claim = refused(R)
    ->  print_message(error, format("piglog2 proof: clause ~w (~w) refused: ~w", [I, Nm/A, R])),
        fail
    ;   Step == clause(I, Nm/A, Claim)
    ->  true
    ;   Step = clause(I, Nm/A, reverted(_)), Claim == unchanged
    ->  true
    ;   print_message(error, format("piglog2 proof: clause ~w (~w): recorded ~q, derived ~q",
                                    [I, Nm/A, Step, Claim])),
        fail
    ),
    I1 is I + 1,
    check_pairs(Ps, Ctx, I1, Steps).

%% proof_check_files(+SourceFile, +GeneratedFile, +ProofFile)
proof_check_files(Src, Gen, Proof) :-
    read_terms_file(Src, ST),
    read_terms_file(Gen, GT),
    read_terms_file(Proof, PT),
    proof_check_terms(ST, GT, PT).

read_terms_file(File, Terms) :-
    setup_call_cleanup(open(File, read, S),
                       read_all(S, Terms),
                       close(S)).

read_all(S, Terms) :-
    read_term(S, T, []),
    (   T == end_of_file -> Terms = []
    ;   Terms = [T|Rest], read_all(S, Rest)
    ).

%% ─── Utilities ───────────────────────────────────────────────────────────────

flatten_goals(B, Gs) :- flatten_goals(B, Gs, []).
flatten_goals(V, [V|T], T) :- var(V), !.
flatten_goals((A, B), Gs, T) :- !, flatten_goals(A, Gs, M), flatten_goals(B, M, T).
flatten_goals(true, T, T) :- !.
flatten_goals(G, [G|T], T).

var_in(V, [H|T]) :- ( V == H -> true ; var_in(V, T) ).

vars_subset([], _).
vars_subset([V|Vs], S) :- var_in(V, S), vars_subset(Vs, S).

vars_union(A, B, C) :-
    append(A, B, AB), list_to_var_set(AB, C).

vars_intersection([], _, []).
vars_intersection([V|Vs], B, C) :-
    vars_intersection(Vs, B, C0),
    ( var_in(V, B) -> C = [V|C0] ; C = C0 ).

list_to_var_set([], []).
list_to_var_set([V|Vs], Out) :-
    list_to_var_set(Vs, R),
    ( var_in(V, R) -> Out = R ; Out = [V|R] ).

positions_vars(Pos, Args, Vars) :- positions_vars_(Pos, Args, Vars).

positions_vars_([], _, []).
positions_vars_([I|Is], Args, Vars) :-
    nth1(I, Args, A), term_variables(A, V1),
    positions_vars_(Is, Args, V2),
    vars_union(V1, V2, Vars).

positions_ground([], _, _).
positions_ground([I|Is], Args, Gr) :-
    nth1(I, Args, A), term_variables(A, AV), vars_subset(AV, Gr),
    positions_ground(Is, Args, Gr).
