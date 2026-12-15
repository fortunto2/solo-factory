# Formal proofs (Lean): checking, releasing, registering

## Shape of the repository

- `Challenge.lean`: the statements a mathematical reader audits (small; registries cap it, e.g.
  1,000 lines and 100 KiB). `Solution.lean` and library files: the proofs. `comparator.json`:
  which theorems are compared; with `definition_names` empty, every definition the statements
  depend on is compared by value, so a definition hidden in the solution cannot change what a
  statement means. Keep such definitions in the Challenge (a second Challenge file is fine).
- `formalization.yaml` (mathlib-initiative schema): sources with `relationship` (`formalizes`,
  `builds-on`), licences, endorsement. Validate it against the published JSON schema; zero errors.
- Pin the toolchain and Mathlib commit in `lean-toolchain` and `lake-manifest.json`.

## Checks before release

1. `lake build` clean; axioms of the compared theorems limited to `propext`, `Quot.sound`,
   `Classical.choice`; no `sorry`; `native_decide` only where the kernel cannot cope, named in
   the paper (it trusts the compiler).
2. Comparator with the default kernel, then with independent kernels (nanoda, con-ron) inside a
   sandbox (bubblewrap on Linux). A run with the sandbox off does not count as the release check.
   Budget memory: a second kernel can need far more RAM than `lake build` (tens of GB on a
   Mathlib-sized export).
3. A statement-fidelity review by two critics: does each theorem say what the paper says, with
   no extra hypotheses, weakened quantifiers or convenient surrogates? A corollary that only holds
   under free hypotheses is labelled "conditional" in the README and the paper.
4. Rust finds, Lean checks: heavy computation emits a certificate that Lean checks; split it into
   one file per chunk so the build runs in parallel.

## Release

Tag, GitHub release, Zenodo software DOI from `git archive` of the tag, concept DOI in the README
(`release-pipeline.md` steps 4 and 5). A change that alters what is compared is a new version,
not an edit of the tag.

## Registries (Palomar)

Read the registry's own agent instructions before every submission; rules change between
releases. As of late 2026:

- **Every regular `.lean` file must use Lean's module system** (`module` header; comments may
  precede it, module docs follow it), at most 10,000 lines per file. Porting is more than adding
  the header: `public import` where the interface needs it, `public` declarations, exposed
  definition bodies. Rebuild and rerun the comparator after porting. Check this before tagging the
  version you intend to register.
- A **mechanical preflight** with the registry's reusable GitHub workflow (`mode: full`, pinned
  pipeline commit, the comparator path and the authorization relationship in `options`) must
  report `status: pass` before intake. A local build or standalone comparator run is not
  equivalent.
- **Agents never drive the browser sign-in.** The agent path proves write access with the
  authenticated `gh`: intake → a lightweight verification tag at the commit → a secret gist with
  the challenge → verify → delete both. Before step one, show the author the repository, commit,
  comparator path and the relationship answer, and get their agreement: the relationship is a
  permanent claim about them.
- Registration publishes permanently; it needs the author's explicit instruction after they have
  seen the private review.
