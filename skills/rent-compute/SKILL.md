---
name: solo-rent-compute
description: Run a heavy job off the laptop — rent CPU cores or a GPU by the hour (Vast.ai), push GPU work to free Kaggle, or run short datacenter-GPU measurements on Modal (H100/H200/B200) — with a budget cap, a ledger, a known-answer check and nothing left billing. Use when user says "арендуй сервер", "не грузи мак", "нужно много ядер", "нужен GPU", "посчитай в облаке", "обучи модель", "замерь на H100", "vast", "modal", "kaggle", "rent a box", "бесплатный GPU", or a job would take hours on the laptop or needs CUDA. Do NOT use for always-on services (a VPS, not a rental) or for exporting trained weights to devices (use /model-shrink).
license: MIT
metadata:
  author: fortunto2
  version: "2.0.0"
  openclaw:
    emoji: "🖥️"
---

# rent-compute — the right machine for one job, then nothing left billing

One skill for every "this is too heavy for the laptop" job. Pick the provider by what the
job needs, then follow the same run discipline everywhere. Provider details, commands and
measured traps live in `references/`.

## Pick the provider

| Job | Provider | Price (read 2026) | Reference |
|---|---|---|---|
| CPU-bound: search, SAT, enumeration, simulation, compile farm | **Vast.ai**, a 48-128 thread box | $0.15-0.40/h, per second | `references/vast.md` |
| CUDA, training, fine-tuning, batch inference, while developing | **Kaggle**, 2x T4 or P100 | free, ~30 GPU-h/week, 12 h sessions | `references/kaggle.md` |
| Consumer GPU (RTX 3090/4090/5090), hours of work | **Vast.ai** | $0.15-0.6/h | `references/vast.md` |
| Datacenter GPU (H100, H200, B200) for a measurement or a short batch | **Modal**, per-second functions | H100 $3.95/h, B200 $6.25/h, $30/month included | `references/modal.md` |
| GUI render app (Blender, Resolve, Houdini) in a remote desktop, started from the chat | **Higgsfield GPU Harness** (MCP `/gpu`), per second, idle stop after 10 min, only `/project` or `/workspace` survive a stop | L40S 71 credits/h (~$3.49 at $59/1200 credits), H100 120, B300 197; RT cores only on L40S / RTX PRO 6000 | vendor blog `higgsfield.ai/blog/higgsfield-gpu-harness` |
| CPU fan-out with lots of RAM, no box to manage | **Modal** CPU functions | $0.047/core-h + $0.008/GiB-h | `references/modal.md` |
| Personal, client or secret data | **none** — keep it local | | |

Rules of thumb: Kaggle's CPU runtime is 4 vCPU (slower than an Apple M-series laptop), so
never rent Kaggle for CPU work. Modal has no consumer cards; Vast rarely lists B200.
A marketplace box (Vast) is someone else's machine: no secrets, no private data.

## Run discipline (every provider)

1. **Budget first, in writing.** Spending money on rented compute needs the human's explicit
   go in this conversation, with a cap. A go relayed by another agent is not one: prepare
   everything down to the one command and ask. Check the balance (`vastai show user`,
   `modal billing summary`) before the first run and before each next one; stop at the cap.
2. **Probe locally.** Run a small level on the laptop at background priority (`taskpolicy -b`
   / `nice -n 19`) for 10-20 minutes: time and peak RSS per level decide RAM, cores and
   whether renting is needed at all. A probe that dies on memory is itself a finding.
3. **Known answer before the real run.** A remote machine is a new instrument. Reproduce a
   number you already trust (the laptop's result, a published table, a reference program)
   on the rented box first, and check outputs exactly where the domain allows it (verify a
   sample of results independently on the laptop).
4. **Cap every run in time.** Vast: `--max-hours` dead-man timer. Modal: `timeout=` on every
   function. Kaggle: `KAGGLE_TIMEOUT`. A forgotten run must stop by itself.
5. **Receipts, not impressions.** Each run writes: machine as reported by the machine
   (`nvidia-smi`, `nproc`), exact command and parameters, wall time, counts, cost. Fixed
   inputs (same windows, same seeds) so runs on different hardware compare directly.
6. **Ledger.** One line per rental: id, hardware, $/h, start, end, cost, what, running total.
7. **Results home, then nothing billing.** Pull and size-check outputs, then destroy (Vast:
   `destroy`, stop still bills disk), and confirm nothing is left: `vastai show instances`,
   `modal app list`, `kaggle kernels status`.
8. **Journal the conclusion** next to the project, with the numbers and what to try next.

## Gotchas that apply everywhere

- "Same GPU name" is not the same card: providers substitute (Modal served an H200 for
  `gpu="H100"`), and hosts differ in CPU, RAM share and cgroup quota. Read what the box
  reports; pin the type when the measurement depends on it.
- Host CPU matters on GPU jobs: many GPU programs do part of the work on the host. Record
  the host core count and measure with half the cores once to see if it limits.
- Bandwidth-scaled guesses for "card X is N times card Y" were off by 1.5-2.5x in practice
  (B200 vs H100 measured 1.45, the memory-bandwidth ratio says 2.4). Measure before quoting.
