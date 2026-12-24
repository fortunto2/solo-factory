# Vast.ai: rent a box by the hour (CPU cores or a GPU)

Vast.ai is a marketplace of other people's servers. Most listings are GPU boxes, but each one
carries a big CPU, and a rental gives you a share of its threads and RAM. For CPU-bound work
(exhaustive search, SAT, enumeration, simulation) a 48-96 thread box costs about $0.15-0.40/h,
billed per second, which is 5-10x cheaper than AWS on-demand or Hetzner CCX in 2026.

## One-time setup

1. `uv tool install vastai`
2. API key: console → Keys → create. Keep it in the OS keychain, then write the file the CLI
   reads: `security find-generic-password -s vast-api-key -w > ~/.config/vastai/vast_api_key`
   (`chmod 600`). Never paste the key into a chat or a tool argument.
3. A dedicated SSH key: `ssh-keygen -t ed25519 -N "" -f ~/.ssh/vast_ed25519`, then
   `vastai create ssh-key "$(cat ~/.ssh/vast_ed25519.pub)"`. Add it **before** renting: keys
   added later reach a running box only through `vastai attach ssh`.
4. Credit: the human tops up in Billing. Payment details are theirs to enter.

## Fast path: `scripts/vastbox.py`

One script over the `vastai` CLI, boxes addressed by label (state in `~/.cache/vastbox/`):

```bash
S=${CLAUDE_PLUGIN_ROOT}/skills/rent-compute/scripts/vastbox.py
$S pick --min-threads 64            # offers ranked by threads x CPU generation per dollar
$S up job1 --bootstrap setup.sh     # rent the best, wait for ssh, run setup.sh on it
$S push job1 ./code /root/w/        # rsync up
$S ssh job1 'tmux new -d -s run "./prog > run.log 2>&1; echo EXIT \$? >> run.log"'
$S ls                               # boxes, $/h, credit
$S pull job1 /root/w/out ./out      # results home
$S down job1 --yes                  # destroy (irreversible, pull first)
$S log                              # ledger: every rental, running hours, ~cost; what is LIVE is asked from Vast
$S deals --bid --max 0.6            # offers under $0.6 per 1000 speed-adjusted thread-hours; silent if none
```

**Interruptible is 3-6x cheaper.** `deals --bid` prices offers by their minimum bid. An outbid box
pauses (bills disk only) and resumes when the price falls back, so it fits work that survives a
pause: queue workers whose jobs re-lease, checkpointed runs. A long run with no checkpoint stays
on-demand. Rent one with `vastai create instance ID --bid_price P ...`. Prices are per thread
scaled by CPU generation (the GEN table), so a 256-thread Xeon Phi at $0.06/h does not top the list.
Monthly prepay ("reserved") discounts are set per host and are zero on most CPU-heavy offers.
Listings with 0 GB RAM at $0.01/h are placeholders, not machines; `deals` filters them out.

**On/off without forgetting.** `up --max-hours 12` (or `deadman job1 12` later) arms a
dead-man timer on the box: it stops itself through the instance's own API key, so a
forgotten rental only bills disk. `run job1 CMD` starts the job in tmux and writes
`/root/w/.done` with the exit code; `watch job1 --pull /root/w/out --local ./out --then stop`
polls for it, pulls, checks something arrived, then stops (or `--then down`). `stop`/`start`
pause and resume by hand. A stopped box may fail to start if the host rented its GPUs to
someone else, so pull before stopping anything you need.

Switching machines is `up job2` on a better offer, push the last checkpoint, resume, then
`down job1`. The ranking is rough: EPYC 9xxx counts 2x a 2017 Xeon per thread, EPYC 7xxx 1.4x.

## Workflow

1. **Probe locally first.** Run the job's small levels on the laptop at background priority
   (`taskpolicy -b` on macOS, `nice -n 19` on Linux) for 10-20 minutes. Record time and peak
   RSS per level; extrapolate. This decides RAM, thread count and whether renting is needed.
2. **Pick by price per thread, not by GPU.** Filter on CPU:
   ```bash
   vastai search offers 'verified=true rentable=true cpu_cores_effective>=48 cpu_ram>=64 reliability>=0.98 disk_space>=60' -o 'dph_total' --limit 10
   ```
   `cpu_cores_effective` is your share. Your RAM is `cpu_ram * effective / cpu_cores`, not
   the host total. Offers disappear in minutes; re-query right before renting.
3. **Rent** a plain image, SSH runtype, a label:
   ```bash
   vastai create instance <OFFER_ID> --image ubuntu:24.04 --disk 40 --ssh --direct --label <task>
   vastai show instances        # wait for "running", read ssh host/port
   ```
4. **Connect without the agent's key pile.** Many keys in ssh-agent cause "Too many
   authentication failures" before yours is tried. Use
   `ssh -F /dev/null -o IdentitiesOnly=yes -i ~/.ssh/vast_ed25519 -p <PORT> root@<IP>`
   (direct port from `vastai show instance <ID> --raw`, field `ports["22/tcp"]`).
5. **Build there, verify there.** `apt-get install -y build-essential tmux`, build from source
   what the job links (e.g. nauty: its headers are included as `<nauty/nauty.h>`, so symlink
   the source dir as `inc/nauty`). Then run one **known-answer case** and compare with the
   laptop's number before the real run. A remote box with a different CPU is a new instrument.
6. **Run inside tmux**, log to a file, write `EXIT $?` at the end:
   `tmux new -d -s job "./prog args > job.log 2>&1; echo EXIT \$? >> job.log"`.
7. **Watch the money.** `vastai show user` (credit) and the instance's `dph_total`. Storage
   bills even when the box is stopped.
8. **Pull results, then destroy.** `rsync -e "ssh ..." root@IP:/root/w/out ./` and check sizes,
   then `vastai destroy instance <ID>`. Stop is not enough: disk keeps billing. Destroy is
   irreversible, so copy first.

## Traps

- **A forking job outlives its parent.** Killing the PID you started leaves its forked workers
  running as orphans (PPID 1); on 2026-12-04 one such worker of a stopped laptop probe grew to
  25 GB and pushed the Mac into swap. Stop the whole process group: `kill -- -$(ps -o pgid= -p PID)`,
  then check `pgrep -fl <prog>` is empty. A watcher that stops a probe must do the same.

- Marketplace hosts can vanish. Long jobs must checkpoint (write each finished level) so a
  new box can resume.
- The rental is someone else's machine: no secrets, no private data on it.
- `make -j` with the full thread count on a shared host can be slower than half; measure.
- A rental billed per second still bills while you think. Destroy as soon as results are home.

## GPU offers

The same marketplace rents single consumer and datacenter cards:

```bash
vastai search offers 'gpu_name=RTX_5090 num_gpus=1 rentable=true cuda_vers>=12.8' -o 'dph_total' --raw
```

`gpu_name` uses underscores (`RTX_4090`, `H100_SXM`, `H100_PCIE`). Read `cpu_cores_effective`
and `cpu_ram` too: many GPU programs run part of the job on the host, and cheap GPU boxes
often have 8-16 cores. Prices on 2026-12-04: RTX 3090 from $0.15/h, 4090 $0.37, 5090 $0.49,
L40S $0.57, H100 SXM $2.40. `verified=true` is a filter in the query string; a malformed one
silently returns no offers instead of an error.
