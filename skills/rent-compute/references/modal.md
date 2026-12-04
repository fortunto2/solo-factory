# Modal: datacenter GPUs (H100, H200, B200) per second, from a Python file

Modal runs Python functions in containers on its GPUs and bills per second of container
time. No box to rent, log into or destroy: a function starts, returns, and billing stops.
That makes it the right tool for **short measurements on datacenter cards** (H100, H200,
B200, A100, L40S) that marketplace hosts rarely list, and for CPU fan-out with a lot of RAM.
It has no consumer cards (RTX 3090/4090/5090): for those use Vast.ai (`vast.md`).

Rates read with `modal billing rates` on 2026-12-04: H100 $3.95/h, B200 $6.25/h,
CPU $0.0473 per physical core-hour, memory $0.008/GiB-hour. A GPU function's bill is
GPU + the CPU cores and memory you request on top. The Starter plan includes $30/month.

## One-time setup

```bash
uvx --from modal modal setup        # browser login; token lands in ~/.modal.toml
uvx --from modal modal billing summary
```

**A payment method is required for any GPU function, even on credit.** Without a card the
app refuses to start with `Please add a payment method to use H100 GPU functions` — and it
refuses the whole app, CPU functions included, if the file *declares* a GPU function. The
human adds the card in the dashboard (Settings → Billing); payment details are theirs.
Until then, guard GPU definitions behind an env flag (pattern below) to run CPU prep.

## The shape of a run

```python
import modal

image = (
    modal.Image.from_registry("nvidia/cuda:12.8.1-devel-ubuntu24.04", add_python="3.12")
    .apt_install("build-essential", "cmake", "git")
    .run_commands("git clone ... /src && make -C /src CUDA_ARCH=90")   # build in the image
    .add_local_file("input.txt", "/in/input.txt")
)
app = modal.App("my-bench", image=image)
vol = modal.Volume.from_name("my-inputs", create_if_missing=True)

@app.function(cpu=16, memory=32768, timeout=3600, volumes={"/data": vol})
def prep() -> str:                        # CPU: build big inputs once into the volume
    ...; vol.commit(); return "ok"

@app.function(gpu="H100!", cpu=16, memory=49152, timeout=1500, volumes={"/data": vol})
def measure(q0: int) -> str:              # GPU: short, returns its numbers
    ...

@app.local_entrypoint()
def main(q0: int = 0):
    print(measure.remote(q0))             # write the receipt locally from here
```

```bash
uvx --from modal modal run bench.py::prep
uvx --from modal modal run bench.py::main --q0 6000000000
```

## Gotchas (each one cost a run)

- **`gpu="H100"` may be served by an H200.** Modal upgrades the slot silently; the function
  reported `NVIDIA H200, 143771 MiB`. For a measurement, pin it: `gpu="H100!"`. Always print
  `nvidia-smi --query-gpu=name,memory.total,compute_cap --format=csv` into the receipt.
- **Build CUDA code in the image, not in the GPU function.** `nvcc` needs no GPU, and image
  steps run on cheap CPU and are cached. Compile one binary per target (`-arch=sm_90`,
  `sm_100`) and pick by the card at run time.
- **No `-march=native` in the image.** The image is built on one CPU and runs on another; use
  a portable level (`-march=x86-64-v3`) or the binary may die with an illegal instruction.
- **Two `@app.local_entrypoint()`s make bare `modal run file.py` fail** ("App has multiple
  possible entrypoints"); always call `modal run file.py::name`.
- **Return results, do not leave them in the container.** The container's disk is gone when
  the function returns. Return the receipt as a string (or write to a Volume and `commit()`),
  and include stderr: diagnostics printed there (per-kernel stats, assertion text) are
  otherwise lost. Return the head of stderr too, not only the tail: an abort's backtrace
  pushes the assertion message out of a tail.
- **Volumes are read-mostly inputs.** A program that writes a cache next to its input should
  get a copy in `/tmp` first; a copy changes mtime, so mtime-keyed caches rebuild once.
- **Guard GPU functions when the account cannot run them yet:**
  ```python
  if os.environ.get("GPU_FUNCS", "1") == "1":
      @app.function(gpu="H100!", ...)
      def measure(...): ...
  ```
  `GPU_FUNCS=0 modal run bench.py::prep` then works without a card.
- **Billing lags.** `modal billing summary` shows `Metered Cost` minutes behind and
  `Billed Cost` at $0.00 until the invoice; read Metered before each run.
- **Type checkers do not see `modal`** when it runs through `uvx` and is not a project
  dependency: put a bare `# ty: ignore` (rule names differ between ty versions) on the
  import line with the reason.
- Container image pulls and the first build take minutes (a CADO-NFS + CUDA build: 231 s);
  later runs reuse the cached image.
