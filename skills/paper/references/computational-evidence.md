# Computational evidence: the harness behind a result worth citing

How to make a result that others can check rather than believe. Written from records in
mathematics, but the rules hold for measurements, benchmarks and datasets: replace "certificate"
with "the data and the script that regenerates every number".

## Pick work by how it will be proved

- Prefer problems where the computation itself is the proof: an exact certificate, an automatic
  verifier, a checker anyone can rerun. Problems that need a new conceptual proof are lotteries
  unless a proof route is already in hand.
- Before starting, write one line: the result it buys (which table, which number, margin over the
  best rival), whether that alone is publishable, and the date it should land. Re-check rivals
  the same day and again before any claim.
- For a proof problem, aim at the weakest statement that gives the result, not a stronger
  conjecture behind it, and compute only the finite cases the proof needs.

## Known answer first

A verifier or pipeline that has not reproduced a known number is not trusted. Reproduce the
current best (or a published value) before the first new run, and keep that control in the test
suite so every change re-proves it.

## Separate finding from checking

- The fast engine (Rust, GPU, a solver) finds and emits a short certificate: the witnesses,
  per-case sums, rational bounds, hashes of inputs.
- A small independent checker verifies the certificate: a second implementation in another
  language, a brute-force cross-check on small cases, or a proof assistant. Never let the checker
  call the engine (in Lean: no FFI): it would trust it, and the check would be worth no more than
  the engine.
- Outward rounding for floating point; exact rationals where the claim is exact.

## Audit every input you did not compute

Every result lists its external inputs (constants, lemmas, tables, other people's certificates)
with where each comes from and how it was checked. A number imported from a published paper can
be wrong and can propagate through several later bounds before anyone notices. An unchecked input
is a task, not a footnote.

## Every check grows the core

Verifying someone else's result leaves two things besides the verdict: a reusable kernel with a
known-answer test from that result, and a note of what their method does better than yours with a
measured timing. When theirs is faster, port it.

## Probe small, then scale wide

A computation that splits into independent pieces is first timed on one machine (a known-answer
check plus a time sample gives cost per piece), then fanned out to as many cheap machines as
finish it in hours. Checkpoint pieces so interruptible machines can be used. Rented machines are
destroyed the minute their work ends.

## Reviews that catch errors

- Two critics from different model families, each given the artifact and the data, not the
  author's summary. Ask one to re-derive the headline numbers by a second route.
- A finding is fixed in the source and every copy (paper, README, deposit, pull request) at once.

## Visibility without giving away the next step

Publish results, independent verifications of others' results (with numbers and the checking
code), and credits as soon as they are ready. Keep private what a rival could use now: a new
lever, the breakdown that shows where the next improvement is, open cases. Seal it (a dated
SHA-256 of the private note) if priority matters, and publish the method with the result built
on it.

## What a reader should be able to do in ten minutes

1. Clone one tag.
2. Run one script that fetches pinned inputs, checks hashes and reruns the certificate check.
3. See PASS, the headline number, wall time and memory, and a list of what the script does not
   cover.
