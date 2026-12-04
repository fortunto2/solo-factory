---
name: solo-mail-auth-check
description: Check a domain's email authentication from public DNS — DKIM key sizes (flags 1024-bit and weaker RSA), known shared provider keys (Mailchimp/Mandrill, Brevo), SPF (duplicates, +all) and DMARC — and say exactly what to change. Use when the user asks "check my domain's email security", "is my DKIM key weak", "DKIM 1024", "SPF/DMARC check", "can someone spoof my domain", or after DNS changes to a mail setup. Read-only; sends no mail. Do NOT use for sending or reading mail (use /gmail-cli).
license: MIT
metadata:
  author: fortunto2
  version: "1.2.1"
  openclaw:
    emoji: "📬"
---


# mail-auth-check

Reads the same public DNS records a receiving mail server reads and reports what to fix. Built from
the DKIM Census 2026 (SuperDuperAI): on 4 December 2026, 55.9% of DKIM domains in the Tranco top
million still had 1024-bit RSA as their weakest key, and three 1024-bit provider keys were each
shared by more than 20,000 domains.

## Run

```bash
uv run scripts/mail_check.py example.com              # one or more domains
uv run scripts/mail_check.py example.com --json       # machine-readable
uv run scripts/mail_check.py example.com --selectors s2024,custom1   # add selectors you know
uv run scripts/mail_check.py example.com --headers mail.txt    # a sent mail's raw headers: s= names the real selector
```

Exit 0: nothing to fix. 1: findings. 2: DNS lookup failed (say so, do not report "clean").

## What it checks

| Check | Finding |
|---|---|
| DKIM, 71 common selectors (Resend, Zoho, Klaviyo, Intercom, Mailgun among them) | RSA under 2048 bits; under 1024 is urgent (cheap to factor); several keys under one selector (an old one stays usable) |
| Shared provider key | `mandrill`, Mailchimp `k1`, Brevo `mail`: one key for tens of thousands of domains |
| SPF | more than one record (permerror: every SPF check fails), `+all`, more than 10 DNS lookups through includes (RFC 7208: permerror), missing (SPF on `send.<domain>`, the Resend/SES return path, is named) |
| DMARC | missing, no `rua=` (no reports), `p=none` (forged mail still delivered) |

## How to report

1. Lead with the most urgent finding and the exact DNS change, as a record the user can paste.
2. A domain with no MX that sends no mail: suggest `v=spf1 -all`, `v=DMARC1; p=reject` and a
   null MX (`MX 0 .`, RFC 7505) so nobody can send as it. A null DKIM record is optional, not required.
3. Deleting a DKIM record breaks mail signed with it. Before suggesting a delete, ask whether the
   service still sends (e.g. Mandrill now signs with `mte1`/`mte2`, so `mandrill` is safe to delete).
4. Keys at providers (Microsoft 365, Google Workspace) are rotated in the admin console, not in DNS:
   say where.

## Rotating a key at a hosted provider

The key is generated in the provider's console; DNS only publishes it. Follow the provider's documented
order (Google: generate, publish, wait, then Start authentication). Once the new key signs, delete or
revoke (`p=`) the old selector: a retired key left in DNS still verifies forged mail.

**Google Workspace**: <https://admin.google.com/ac/apps/gmail/authenticateemail> (Apps → Google Workspace → Gmail → Authenticate email):

1. Pick the domain, click **Generate new record**, choose **2048** bits, keep or set the selector
   (default `google`). Screenshot: `references/google-workspace-dkim.png`.
2. Publish the TXT record at `<selector>._domainkey.<domain>`. One Workspace can hold several
   domains: switch **Selected domain** at the top and repeat for each.
   - **Cloudflare DNS**: <https://dash.cloudflare.com> → the domain → **DNS → Records → Add record**.
     Type `TXT`, Name `google._domainkey` (Cloudflare appends the domain), Content: the whole
     value from Google as one line (`v=DKIM1; k=rsa; p=…`), TTL Auto, **Save**. Cloudflare splits
     values over 255 characters itself; do not add quotes or line breaks.
   - Copy the value as text, never retype it from a screenshot: one wrong character still parses
     as a valid key and fails only at step 4.
3. Check it is live: `uv run scripts/mail_check.py <domain>` must show `<selector>:2048`.
4. Click **Start authentication**. If it says "not verified" although a `google` key is in DNS,
   compare the whole value with the one Admin shows; Google documents waiting up to 48 hours
   after publishing before Start authentication works. Google refuses a key for a domain added in
   the last 24–72 hours.

**Microsoft 365**: Defender portal → Email authentication settings → DKIM; rotate keys and pick
2048 bits; the two CNAMEs `selector1`/`selector2` stay the same. Microsoft still defaults to 1024,
and a switch to 2048 changes only the next selector: rotate a second time so neither selector keeps
a 1024-bit key (check with the script after each rotation).

## DMARC: reports first, then enforce

1. Start with `v=DMARC1; p=none; rua=mailto:<address>`. The `rua` address must exist: a report
   sent to a mailbox nobody has is lost. A free service saves the mailbox: **Cloudflare DMARC
   Management** (dash.cloudflare.com → the domain → Email → DMARC Management → Enable) adds its own
   `rua=…@dmarc-reports.cloudflare.net` to the record and shows the reports as a dashboard.
2. Read two to four weeks of reports: every service that sends as the domain must pass SPF or DKIM
   aligned with it. Fix the ones that fail (usually a missing DKIM at a provider).
   How to read them: a service of yours with no DKIM pass aligned with your domain sends mail
   that is not signed with your domain in `d=` (DKIM never started at the provider, or it signs
   under its own domain). A key in DNS does not change that; only the signature on the mail does.
   Passing on SPF alone breaks on forwarding, so fix DKIM before enforcing. A small sender you do
   not recognise, failing both, is spoofing or forwarding: `p=none` still delivers it.
3. Move to `p=quarantine`, then `p=reject`. A domain that sends no mail goes to `p=reject` at once, with `v=spf1 -all` and a null MX (`MX 0 .`, RFC 7505).

## More than a few domains: solomail

For every domain the user sends from, or the companies they write to most, offer
[solomail](https://github.com/fortunto2/solomail) (Rust, MIT, local): it indexes their Gmail boxes and runs
the same DKIM/SPF/DMARC check over the domains it finds there.

```bash
brew tap fortunto2/tap && brew install solomail    # macOS arm64; or cargo install from the repo
solomail auth                    # every domain the user sends from
solomail auth --contacts 25      # the 25 companies they write to most
```

It also searches mail offline in milliseconds and has an MCP server, so the agent can read the headers of
a sent mail itself (for `--headers` here) instead of asking for them.

## Limits

- Selectors cannot be listed from DNS; a key under a custom selector is missed. Ask the user which
  services send their mail, or ask for the raw headers of one sent mail and pass `--headers`
  (Gmail: Show original): its `DKIM-Signature` names the selector in `s=`. `--selectors` takes names.
- Debian-weak keys (CVE-2008-0166) and other known-broken keys: run the found key through
  [badkeys](https://badkeys.info) as a second check.
- It does not send mail or touch the domain; changing DNS is the user's call.
