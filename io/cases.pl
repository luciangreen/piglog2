%% io/cases.pl
%% The programs and inputs behind io/ios.txt: 10 programs, 20 inputs each.
%% Each case converts the program with piglog_prove/4, runs the query on the
%% source and on the converted program, and records the claim, both answer
%% lists and the verdict.

:- module(io_cases, [case/4, programs/1]).

:- use_module(library(lists)).

%% programs(-Programs): Name-Terms.
programs([
    sum_len - [ (:- piglog_cost(sum_of/2, 40.0)), (:- piglog_cost(len_of/2, 40.0)),
                (p(L, S, N) :- sum_of(L, S), len_of(L, N)),
                (sum_of(L, S) :- sum_list(L, S)),
                (len_of(L, N) :- length(L, N)) ],
    moded   - [ (:- piglog_mode(p(+, -, -))),
                (:- piglog_cost(sum_of/2, 40.0)), (:- piglog_cost(len_of/2, 40.0)),
                (p(L, S, N) :- sum_of(L, S), len_of(L, N)),
                (sum_of(L, S) :- sum_list(L, S)),
                (len_of(L, N) :- length(L, N)) ],
    pairs   - [ (:- piglog_cost(pick/2, 40.0)), (:- piglog_cost(pick2/2, 40.0)),
                (p(L, A, B) :- pick(L, A), pick2(L, B)),
                (pick(L, X) :- member(X, L)),
                (pick2(L, X) :- member(X, L)) ],
    count_up - [ (:- piglog_cost(up/3, 40.0)), (:- piglog_cost(dbl/2, 40.0)),
                (p(N, A, B) :- up(0, N, A), dbl(N, B)),
                (up(I, N, I) :- I >= N, !),
                (up(I, N, R) :- I1 is I + 1, up(I1, N, R)),
                (dbl(N, M) :- M is N * 2) ],
    fib     - [ (:- piglog_cost(fib/2, 40.0)), (:- piglog_cost(dbl/2, 40.0)),
                (p(N, A, B) :- fib(N, A), dbl(N, B)),
                fib(0, 0), fib(1, 1),
                (fib(N, F) :- N > 1, N1 is N - 1, N2 is N - 2,
                              fib(N1, F1), fib(N2, F2), F is F1 + F2),
                (dbl(N, M) :- M is N * 2) ],
    structural - [ (:- piglog_cost(len/2, 40.0)), (:- piglog_cost(tot/2, 40.0)),
                (p(L, A, B) :- len(L, A), tot(L, B)),
                len([], 0),
                (len([_|T], N) :- len(T, N0), N is N0 + 1),
                tot([], 0),
                (tot([X|T], S) :- tot(T, S0), S is S0 + X) ],
    impure  - [ (:- piglog_cost(loud/2, 40.0)), (:- piglog_cost(dbl/2, 40.0)),
                (p(X, A, B) :- loud(X, A), dbl(X, B)),
                (loud(X, X) :- with_output_to(string(_), writeln(X))),
                (dbl(N, M) :- M is N * 2) ],
    three   - [ (:- piglog_cost(s1/2, 40.0)), (:- piglog_cost(s2/2, 40.0)),
                (:- piglog_cost(s3/2, 40.0)),
                (p(L, stats(A, B, C)) :- s1(L, A), s2(L, B), s3(L, C)),
                (s1(L, S) :- sum_list(L, S)),
                (s2(L, M) :- max_list(L, M)),
                (s3(L, M) :- min_list(L, M)) ],
    cpu_work - [ (:- piglog_cost(score_a/2, 40.0)), (:- piglog_cost(score_b/2, 40.0)),
                (p(D, analysis(W, N)) :- score_a(D, W), score_b(D, N)),
                (score_a(D, S) :- length(D, L), work(500, W), S is L + W),
                (score_b(D, S) :- sum_list(D, T), work(700, W), S is T + W),
                (work(I, R) :- work_(I, 0, R)),
                (work_(0, A, A) :- !),
                (work_(I, A, R) :- I > 0, A1 is (A + I) mod 1000003, I1 is I - 1,
                                   work_(I1, A1, R)) ],
    text    - [ (:- piglog_cost(alen/2, 40.0)), (:- piglog_cost(up/2, 40.0)),
                (p(A, N, U) :- alen(A, N), up(A, U)),
                (alen(A, N) :- atom_length(A, N)),
                (up(A, U) :- upcase_atom(A, U)) ]
]).

%% case(?N, -Program, -Query, -Template): case N is input I of program K,
%% N = (K - 1) * 20 + I.
case(N, Prog, Query, Template) :-
    programs(Ps),
    nth1(K, Ps, Prog-_),
    between(1, 20, I),
    N is (K - 1) * 20 + I,
    query(Prog, I, Query, Template).

list_input(I, L) :- J is I - 1, numlist(0, J, L0), maplist([X, Y]>>(Y is (X * 7 + I) mod 11), L0, L).

query(sum_len, I, p(L, S, N), S-N) :- list_input(I, L).
query(moded, I, p(L, S, N), S-N) :- list_input(I, L).
query(pairs, I, p(L, A, B), A-B) :- K is I mod 5 + 1, numlist(1, K, L).
query(count_up, I, p(N, A, B), A-B) :- N is I - 1.
query(fib, I, p(N, A, B), A-B) :- N is I - 1.
query(structural, I, p(L, A, B), A-B) :- list_input(I, L).
query(impure, I, p(I, A, B), A-B).
query(three, I, p(L, R), R) :- list_input(I, L).
query(cpu_work, I, p(L, R), R) :- list_input(I, L).
query(text, I, p(A, N, U), N-U) :-
    nth1(I, [a, bb, hello, world, prolog, piglog, x, yz, abc, concurrency,
             mnn, detlog, starlog, loop, plop, algebra, s2a, types, proof, ok], A).
