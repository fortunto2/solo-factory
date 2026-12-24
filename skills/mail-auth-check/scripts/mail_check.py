# /// script
# requires-python = ">=3.11"
# dependencies = ["dnspython>=2.6", "cryptography>=42"]
# ///
"""Check one or more domains' email authentication: DKIM key sizes, known shared provider keys,
SPF and DMARC. Reads public DNS only, the same lookups a receiving mail server makes.

usage: uv run mail_check.py example.com [more.com ...] [--json] [--selectors a,b] [--headers FILE]
Exit code: 0 nothing to fix, 1 at least one finding, 2 a lookup failed (the report may be partial).
"""

import argparse
import base64
import hashlib
import json
import re
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import dns.exception
import dns.resolver
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import ed25519, rsa

HERE = Path(__file__).parent
# fallback when run from a URL (uv run https://…/mail_check.py): no selectors.txt beside it.
# tests/test_harness.py keeps it equal to selectors.txt
EMBEDDED_SELECTORS = "20161025 20210112 20230601 a1 amazonses api brevo1 brevo2 cf2024-1 cm default default1 dk dkim dkim1 dkim2 email everlytickey1 everlytickey2 fm1 fm2 fm3 google google2048 hs1 hs2 intercom k1 k2 k3 key1 key2 kl kl2 krs litesrv m1 mail mail1 mail2 mailjet mailo mailru mandrill ml mta mte1 mte2 mx mxvault pic pm protonmail protonmail2 protonmail3 resend s1 s1024 s2 s2048 selector selector1 selector2 sig1 sm smtp smtp1 zendesk1 zendesk2 zmail zoho".split()
SELECTORS = (
    (HERE / "selectors.txt").read_text().split()
    if (HERE / "selectors.txt").exists()
    else EMBEDDED_SELECTORS
)

# sha256 of the RSA modulus (hex, as format(n, "x"), then bytes) of 1024-bit keys that one provider
# publishes for tens of thousands of customers. Source: DKIM Census 2026 (Tranco top 1M, 4 Dec 2026).
SHARED = {
    "250a14c258c3d807cf52f88deeb866259205097bd7b52a1612a9e1a76038514f": "Mailchimp/Mandrill legacy `mandrill` record (27,153 domains). Mandrill's current setup is mte1/mte2 (2048-bit): if your mail headers still show s=mandrill, add mte1/mte2 in Mandrill first, then delete this record.",
    "413bf06adbef1c63b77d939fbde81feb08bbc0de826f9547c7118f72131d5f55": "Mailchimp `k1` (CNAME to dkim.mcsv.net, 23,851 domains). Only Mailchimp can rotate it; k2/k3 are 2048-bit.",
    "3d0ad0e10f84d375fdc3887ff5dfa72a53fdc436f2dbd866544646f78c9a6f1f": "Brevo (ex-Sendinblue) copied `mail` record (20,848 domains). Re-authenticate the domain in Brevo, or delete it if unused.",
}


class LookupFailed(Exception):
    """DNS gave no answer (timeout, SERVFAIL): the record is unknown, not missing."""


def txt(name: str) -> list[str]:
    try:
        ans = dns.resolver.resolve(name, "TXT", lifetime=6)
    except (dns.resolver.NXDOMAIN, dns.resolver.NoAnswer):
        return []
    except dns.exception.DNSException as e:
        raise LookupFailed(f"TXT {name}: {type(e).__name__}") from e
    return ["".join(s.decode(errors="replace") for s in r.strings) for r in ans]


def tags(record: str) -> dict[str, str]:
    out = {}
    for part in record.split(";"):
        if "=" in part:
            k, v = part.split("=", 1)
            out[k.strip().lower()] = "".join(v.split())
    return out


def dkim_key(record: str) -> dict:
    t = tags(record)
    p = t.get("p")
    if p is None:
        return {"err": "no p= tag"}
    if p == "":
        return {"revoked": True}
    try:
        der = base64.b64decode(p + "=" * (-len(p) % 4))
        key = serialization.load_der_public_key(der)
    except Exception:  # noqa: BLE001  a broken record is a finding, not a crash
        return {"err": "unparsable key"}
    if isinstance(key, ed25519.Ed25519PublicKey):
        return {"alg": "ed25519", "bits": 256}
    if isinstance(key, rsa.RSAPublicKey):
        n = key.public_numbers().n
        fp = hashlib.sha256(bytes.fromhex(format(n, "x"))).hexdigest()
        return {"alg": "rsa", "bits": key.key_size, "shared": SHARED.get(fp)}
    return {"err": "unknown key type"}


def spf_open(record: str) -> bool:
    """The first `all` term lets anyone send: `+all`, or `all` with no qualifier."""
    for t in record.split()[1:]:
        if re.fullmatch(r"[+~?-]?all", t, re.IGNORECASE):
            return t[0] not in "-~?"
    return False


def spf_lookups(
    record: str, seen: frozenset = frozenset(), depth: int = 0
) -> int | None:
    """DNS-querying terms a receiver evaluates (RFC 7208 4.6.4: over 10 is a permerror and SPF
    fails for every mail). include/redirect are followed; a macro include counts once. `seen` is
    the path down to this record: a record that includes itself never ends and returns 11.
    None when a nested record cannot be read, so a guess is never reported as a count."""
    n = 0
    # RFC 7208 4.6.2: terms after `all` are never evaluated; 6.1: redirect= is ignored with `all`
    terms = [x.lstrip("+-~?").lower() for x in record.split()[1:]]
    if "all" in terms:
        terms = [
            x for x in terms[: terms.index("all")] if not x.startswith("redirect=")
        ]
    for t in terms:
        target = (
            t[8:]
            if t.startswith("include:")
            else t[9:]
            if t.startswith("redirect=")
            else None
        )
        if target:
            n += 1
            if target in seen or depth > 10:
                return 11
            if n > 10 or "%" in target:
                continue
            sub = [r for r in txt(target) if r.lower().startswith("v=spf1")]
            if len(sub) != 1:
                return None
            k = spf_lookups(sub[0], seen | {target}, depth + 1)
            if k is None:
                return None
            n += k
        elif t.split(":")[0].split("/")[0] in ("a", "mx", "ptr", "exists"):
            n += 1
    return n


def selectors_from_headers(text: str, domain: str) -> list[str]:
    """s= of every DKIM-Signature signed for this domain (d=) in a mail's raw headers."""
    unfolded = re.sub(r"\r?\n[ \t]+", " ", text)
    out = []
    for line in unfolded.splitlines():
        if line.lower().startswith("dkim-signature:"):
            t = tags(line.split(":", 1)[1])
            if t.get("d", "").lower() == domain and t.get("s") and t["s"] not in out:
                out.append(t["s"])
    return out


def check(domain: str, selectors: list[str]) -> dict:
    findings: list[str] = []
    res: dict = {"domain": domain}
    incomplete: list[str] = []  # what could not be read, when the rest still can

    def maybe_txt(name: str) -> list[str] | None:
        try:
            return txt(name)
        except LookupFailed as e:
            incomplete.append(str(e))
            return None

    try:
        hosts = [
            str(r.exchange).rstrip(".")
            for r in dns.resolver.resolve(domain, "MX", lifetime=6)
        ]
        res["mx"] = sorted(h for h in hosts if h)  # null MX "." (RFC 7505): no mail
    except dns.resolver.NoAnswer:
        res["mx"] = []
    except dns.resolver.NXDOMAIN as e:
        raise LookupFailed(f"{domain} does not exist in DNS") from e
    except dns.exception.DNSException as e:
        raise LookupFailed(f"MX {domain}: {type(e).__name__}") from e

    spf = [r for r in txt(domain) if r.lower().startswith("v=spf1")]
    res["spf"] = spf
    if len(spf) > 1:
        findings.append(
            f"{len(spf)} SPF records: receivers treat this as an error (permerror). Merge into one."
        )
    elif not spf:
        send_spf = [
            r
            for r in maybe_txt(f"send.{domain}") or []
            if r.lower().startswith("v=spf1")
        ]
        if send_spf and res["mx"]:
            findings.append(
                f"no SPF on {domain} itself. send.{domain} has one: that covers mail sent through Resend or Amazon SES "
                f"(their return path). Add SPF on {domain} for any other server that sends as it, or `v=spf1 -all` if none does."
            )
        else:
            findings.append(
                "no SPF record"
                + (
                    ": add `v=spf1 -all` if the domain sends no mail."
                    if not res["mx"]
                    else "."
                )
            )
    elif spf_open(spf[0]):
        findings.append("SPF ends in +all: anyone may send as this domain.")
    else:
        try:
            n = spf_lookups(spf[0], frozenset({domain}))
        except LookupFailed as e:
            incomplete.append(f"SPF lookup count not checked, {e}")
            n = None
        if n is not None and n > 10:
            findings.append(
                "SPF needs more than 10 DNS lookups; receivers stop at 10 and SPF then fails for all your mail. "
                "Remove includes of services you no longer use, or replace some with their ip4: ranges."
            )

    dmarc = [r for r in txt(f"_dmarc.{domain}") if r.lower().startswith("v=dmarc1")]
    res["dmarc"] = dmarc[0] if dmarc else None
    if not dmarc:
        findings.append(
            "no DMARC record: add `v=DMARC1; p=none; rua=mailto:...` and move to quarantine/reject."
        )
    else:
        if "rua=" not in dmarc[0].replace(" ", "").lower() and res["mx"]:
            findings.append(
                "DMARC has no rua= address: nobody receives the reports that show who sends as this domain."
            )
        if tags(dmarc[0]).get("p", "").lower() == "none":
            findings.append(
                "DMARC is p=none: forged mail is reported but still delivered. Once the reports show only "
                "your own senders passing, move to quarantine, then reject."
            )

    wildcard = (
        maybe_txt(f"zz-no-such-selector-7q._domainkey.{domain}") or []
    )  # *._domainkey answers every selector

    def selector_txt(s: str) -> list[str] | None:
        try:
            return txt(f"{s}._domainkey.{domain}")
        except LookupFailed:
            return None

    with ThreadPoolExecutor(16) as pool:
        answers = list(pool.map(selector_txt, selectors))
    failed = answers.count(None)
    if failed:
        incomplete.append(
            f"{failed} of {len(selectors)} DKIM lookups failed, so a key may be missing"
        )
    recs = {s: rs or [] for s, rs in zip(selectors, answers, strict=True)}
    keys = []
    for sel, rs in recs.items():
        if (
            sum(
                1
                for r in rs
                if "p=" in r.replace(" ", "") and r not in wildcard and tags(r).get("p")
            )
            > 1
        ):
            findings.append(
                f"DKIM `{sel}`: several keys under one selector. A receiver accepts a signature from any of them, "
                "so an old one stays usable: delete the record you no longer sign with."
            )
        for r in rs:
            if "p=" not in r.replace(" ", "") or r in wildcard:
                continue
            k = {"selector": sel, **dkim_key(r)}
            keys.append(k)
            if k.get("err"):
                findings.append(f"DKIM `{sel}`: {k['err']}.")
            elif k.get("shared"):
                findings.append(
                    f"DKIM `{sel}`: shared 1024-bit provider key. {k['shared']}"
                )
            elif k.get("alg") == "rsa" and k["bits"] < 1024:
                findings.append(
                    f"DKIM `{sel}`: {k['bits']}-bit RSA, factorable cheaply. Rotate to 2048 now."
                )
            elif k.get("alg") == "rsa" and k["bits"] < 2048:
                findings.append(
                    f"DKIM `{sel}`: {k['bits']}-bit RSA. Rotate to 2048, or delete if unused."
                )
    res["dkim"] = keys
    res["dkim_wildcard"] = wildcard[0] if wildcard else None
    if wildcard:
        keys.append({"selector": "*", **dkim_key(wildcard[0])})
    if not keys and res["mx"] and not failed:
        findings.append(
            f"no DKIM key under {len(selectors)} common selectors (custom selectors cannot be listed; check your provider)."
        )
    res["findings"] = findings
    res["incomplete"] = incomplete
    return res


def main() -> int:
    ap = argparse.ArgumentParser(
        description=(__doc__ or "mail-auth-check").splitlines()[0]
    )
    ap.add_argument("domains", nargs="+")
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--selectors", help="comma-separated extra selectors to try")
    ap.add_argument(
        "--headers",
        help="file with a sent mail's raw headers: its DKIM-Signature s= names the real selector",
    )
    a = ap.parse_args()
    sels = SELECTORS + [s for s in (a.selectors or "").split(",") if s]
    hdr = Path(a.headers).read_text(errors="replace") if a.headers else ""
    results = []
    for d in a.domains:
        d = d.strip().lower().rstrip(".")
        extra = [x for x in selectors_from_headers(hdr, d) if x not in sels]
        try:
            results.append(check(d, sels + extra))
        except LookupFailed as e:
            results.append({"domain": d, "error": str(e), "findings": []})
    if a.json:
        print(json.dumps(results, indent=2))
    else:
        for r in results:
            if "error" in r:
                print(
                    f"\n{r['domain']}\n  lookup failed, nothing checked: {r['error']}"
                )
                continue
            keys = (
                ", ".join(
                    f"{k['selector']}:{k.get('bits', '?') if not k.get('revoked') else 'revoked'}"
                    for k in r["dkim"]
                )
                or "none found"
            )
            print(
                f"\n{r['domain']}\n  MX     {', '.join(r['mx']) if r['mx'] else 'none'}\n  SPF    {' | '.join(r['spf']) or 'none'}"
                f"\n  DMARC  {r['dmarc'] or 'none'}\n  DKIM   {keys}"
            )
            for f in r["findings"]:
                print(f"  - {f}")
            for x in r["incomplete"]:
                print(f"  ! incomplete: {x}. Run the check again.")
            if not r["findings"] and not r["incomplete"]:
                print("  ok: nothing to fix")
    if any("error" in r or r["incomplete"] for r in results):
        return 2
    return 1 if any(r["findings"] for r in results) else 0


if __name__ == "__main__":
    sys.exit(main())
