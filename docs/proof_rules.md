# Proving Piglog 2 conversions equivalent

`piglog_write_proved/2` writes the converted program and, beside it, a proof:
one step per clause, in order. `piglog2_proof.pl` derives each step from the
source and the converted program, using only the rules on this page. It does
not use the analyser, the estimator or the transformer, so a mistake in the
converter shows up as a refused step rather than a wrong claim.

```prolog
?- piglog_write_proved(file('prog.pl'), 'prog_par.pl').
Piglog 2: written prog_par.pl and prog_par.pl.proof (proof checked)
?- piglog_proof_check('prog.pl', 'prog_par.pl', 'prog_par.pl.proof').
?- piglog_proof_report(file('prog.pl')).
clause 1 (report/2): converted(same_answers,[])
```

## What `concurrent/3` does

`concurrent(N, [G1, ..., Gk], [])` (SWI-Prolog `library(thread)`) copies each
goal to a worker thread and runs it for its first answer only, as
`once/1` would. When every goal succeeds, it unifies the bindings each goal
made back into the caller. When a goal fails or raises an exception, it
stops the others and fails or raises that exception. With `N = 1` it is
`maplist(once, Goals)`.

## The claims

Each converted clause gets one of these claims. All of them are about calls
in which no grouped goal raises an exception: when one does, both versions
raise an exception or fail, but which one can depend on timing.

| Claim | Meaning | Conditions on every grouped (and reordered) goal |
| --- | --- | --- |
| `same_answers` | The converted clause has exactly the source clause's answers, in the same order, and fails exactly when it fails. | pure, independent, det, terminates |
| `same_answers_if_terminating` | The same, whenever both versions terminate. | pure, independent, det |
| `answer_subset` | Every answer of the converted clause is an answer of the source clause. It may have fewer: `concurrent/3` commits to each goal's first answer. | pure, independent |

A conversion whose goals are not pure or not independent gets no claim. The
step is recorded as `reverted(Reason)` and the source clause is written
instead, so a proved file never contains an unproved conversion.

Each claim lists its **assumptions**: the declarations it rests on.

- `mode(p(+, -))` from `:- piglog_mode(p(+, -)).`: the caller passes the `+`
  arguments ground.
- `declared_deterministic(q/2)` from `:- piglog_deterministic(q/2).`
- `declared_terminates(q/2)` from `:- piglog_terminates(q/2).`

A claim with no assumptions rests only on the rules below.

## The theorem

Let a clause body be `P, G1, ..., Gk, S`, where `P` is the prefix and `S` the
suffix, and let the converted body be `P, concurrent(N, [G1, ..., Gk], []), S`.
Write `V` for the variables known to be ground after `P`.

**Independence.** For i ≠ j, every variable shared by `Gi` and `Gj` is in
`V`.

**Lemma 1.** If every `Gi` is pure and the goals are independent, then the
first answers of `G1, ..., Gk` run one after another are the first answers
of each `Gi` run alone, joined.

*Proof, by induction on k.* For k = 1 there is nothing to show. For k > 1,
the first answer of `G1, ..., Gk` binds only variables of `G1`. A variable of
`G1` that also occurs in a later `Gj` is in `V`, so it is ground already and
the answer cannot bind it. So the later goals start from the same bindings
of their own variables as they would alone, and since they are pure, their
first answers do not depend on anything else. Apply the hypothesis to
`G2, ..., Gk`. ∎

`concurrent/3` computes each `Gi`'s first answer alone, on a copy of the goal,
and joins the bindings. The copy keeps ground subterms unchanged. Each
unbound variable of `Gi` occurs in no other grouped goal, so unifying it back
is the same as binding it in place. By Lemma 1, when `concurrent/3` succeeds,
its bindings are the first answer of the sequential conjunction.

**Theorem.**

1. *(answer_subset)* If every `Gi` is pure and the goals are independent,
   every answer of the converted clause is an answer of the source clause.
   The converted clause's answers are those of `P, (first answer of the
   group), S`, and by Lemma 1 that first answer is the sequential one.
2. *(same_answers_if_terminating)* If also every `Gi` is det (at most one
   answer), the sequential group has no answer after its first. So the two
   clauses have the same answers in the same order. When both versions
   terminate, they also fail in the same cases: the sequential group fails
   exactly when some `Gi` fails, and then `concurrent/3` fails.
3. *(same_answers)* If also every `Gi` terminates (its whole search is
   finite), both versions terminate whenever `P` and `S` do. Then 2 holds
   with no condition.

The condition in 2 is needed. If `G1` loops and `G2` fails, the sequential
group loops, but `concurrent/3` stops `G1` and fails.

**Reordering.** The converter may move a grouped goal to the start of the
group, past goals between them. The checker finds the permutation that turns
the converted body, read in sequence, back into the source body; it refuses
the step (`not_a_reordering`) if there is none. Every pair of goals whose
order changed must be pure and share only variables in `V`. Two such goals
commute: with independent variables, `(A, B)` and `(B, A)` have the same
answers, and the same answers in the same order when both are det. The pair
counts toward the claim like grouped goals. A permutation is a sequence of
swaps of adjacent goals that are out of order, so this covers any
reordering.

**Guards.** For `(ground(Vs) -> concurrent(N, Gs, []) ; Gs-in-sequence)`,
the else branch must be the same goals in the same order (otherwise the
step is refused with `guard_else_differs`). In the then branch, `Vs` is
added to `V`.

## The rules for the conditions

All of them are derived for a **call pattern**: the set of arguments ground
when the goal is called. A property derived for a pattern holds for every
call whose arguments at those positions are ground, so a call with more
arguments ground may use it.

**Ground variables.** At the start of the clause, `V` is the variables of the
head arguments declared `+` (an assumption). Each goal adds the variables it
makes ground. For a built-in, the table `bt/5` in `piglog2_proof.pl` lists
these: for example, `X is E` grounds `X` when `E` is ground, and
`length(L, N)` grounds `N` when `L` is ground. `A = B` grounds one side when
the other is ground. For a user predicate, the argument positions that are
ground on success are found as a fixpoint: start from all positions, assume
them for recursive calls, keep the positions ground at the end of every
clause, and repeat until nothing changes. Assuming the property for the
recursive calls is proof by induction on the height of the derivation.

**Pure.** A goal is pure when it is a built-in in the table (arithmetic,
comparison, unification, type tests, list, atom and string built-ins), a
control construct with pure parts (`,` `;` `->` `\+` `once` `ignore`
`forall` `findall` `aggregate_all` `call/1` `maplist/2..5` with a closure),
a cut, or a user predicate all of whose clauses are pure. Anything else,
including I/O, `assert`, global variables, flags, `with_output_to/2` and
predicates not defined in the program, is not pure.

**Det.** A built-in is det when its table entry says so for the call pattern
(for example, `member/2` is not det; `memberchk/2` is). A conjunction is det
when its goals are. `(C -> T ; E)` is det when `T` and `E` are. A user
predicate is det for a pattern when every clause is det and the clauses are
**mutually exclusive**. A clause is det when every goal after its last
top-level cut is det: the cut removes the alternatives of the goals before
it. Clauses i < j are exclusive when:

- clause i has a top-level cut: if it gives an answer, clause j is never
  tried; or
- at a ground position, the heads have different principal functors (`[]`
  and `[_|_]`, `0` and `1`); or
- at a ground position, the heads' numbers and the leading comparisons in
  the bodies give disjoint intervals: `fib(0, 0)`, `fib(1, 1)` and
  `fib(N, F) :- N > 1, ...` give 0, 1 and (1, ∞).

Recursive calls assume the predicate is det: a greatest fixpoint, again by
induction on derivation height. `:- piglog_deterministic(p/n).` supplies det
when the rules cannot, as an assumption.

**Terminates.** Built-ins in the table terminate when the arguments they need
are ground. `between(L, H, X)` terminates only when `H` is a number in the
source, because a ground variable could be bound to `inf`. A user predicate
terminates when every goal of every clause terminates and every recursive
call decreases one measure, the same argument position `K` (ground in the
pattern) for every recursive call. The measure decreases when:

- **structural**: the recursive argument is a proper subterm of the head
  argument, as in `len([_|T], N) :- len(T, N0), ...`; or
- **integer descent**: the head argument is a variable `N`, the recursive
  argument is `M` with `M is N - C` (C an integer ≥ 1) or `succ(M, N)` earlier
  in the clause, and a guard `N > L` or `N >= L` (L a number) earlier in the
  clause bounds it below.

Recursion through another predicate (mutual recursion), recursion that
counts up, and left recursion are not proved to terminate. Their claims fall
back to `same_answers_if_terminating`, or you can declare
`:- piglog_terminates(p/n).`

## Tests and recorded runs

- `tests/test_proof.pl`: 23 tests. They check each claim and assumption, the
  rules for det and termination, refusals of impure, dependent, dropped and
  reordered goals, and that a proof file with a changed claim, a missing step
  or a changed program is rejected.
- `io/ios.txt`: 200 recorded runs, 10 programs × 20 inputs
  (`io/cases.pl`). Each run records the derived claim, the answers of the
  source and of the converted program, and the verdict. `swipl io/ios.pl
  check` re-runs them and fails if any output changed, or if a verdict
  contradicts its claim (for example, `same_answers` with different answer
  lists).

## Limits

- Exceptions are outside the claims (see above).
- `concurrent_maplist/2,3,4` is not covered. A clause using it is refused.
- Attributed variables (constraints such as `clpfd`) are not pure by these
  rules, because `concurrent/3` copies goals and copying loses constraints.
- The termination rules cover structural and integer-descent recursion only.
- The claims say what the answers are, not how fast they come.
