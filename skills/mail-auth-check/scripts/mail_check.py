# /// script
# requires-python = ">=3.11"
# dependencies = ["dnspython>=2.6", "cryptography>=42"]
# ///
"""Check one or more domains' email authentication: DKIM key sizes, known shared provider keys,
SPF and DMARC. Reads public DNS only, the same lookups a receiving mail server makes.

usage: uv run mail_check.py example.com [more.com ...] [--json] [--selectors a,b]
Exit code: 0 nothing to fix, 1 at least one finding, 2 lookup failure.
"""

import argparse
import base64
import hashlib
import json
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
EMBEDDED_SELECTORS = "20161025 20210112 20230601 a1 amazonses brevo1 brevo2 cf2024-1 cm default default1 dk dkim dkim1 dkim2 email everlytickey1 everlytickey2 fm1 fm2 fm3 google google2048 hs1 hs2 k1 k2 k3 key1 key2 krs m1 mail mail1 mail2 mailjet mailo mandrill ml mta mte1 mte2 mx mxvault pm protonmail protonmail2 protonmail3 s1 s1024 s2 s2048 selector selector1 selector2 sig1 sm smtp smtp1 zendesk1 zendesk2".split()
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


def txt(name: str) -> list[str]:
    try:
        ans = dns.resolver.resolve(name, "TXT", lifetime=6)
    except (dns.resolver.NXDOMAIN, dns.resolver.NoAnswer, dns.resolver.NoNameservers):
        return []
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


def check(domain: str, selectors: list[str]) -> dict:
    findings: list[str] = []
    res: dict = {"domain": domain}
    try:
        res["mx"] = sorted(
            str(r.exchange).rstrip(".")
            for r in dns.resolver.resolve(domain, "MX", lifetime=6)
        )
    except (dns.resolver.NXDOMAIN, dns.resolver.NoAnswer, dns.resolver.NoNameservers):
        res["mx"] = []
    except dns.exception.Timeout:
        res["mx"] = None

    spf = [r for r in txt(domain) if r.lower().startswith("v=spf1")]
    res["spf"] = spf
    if len(spf) > 1:
        findings.append(
            f"{len(spf)} SPF records: receivers treat this as an error (permerror). Merge into one."
        )
    elif not spf:
        findings.append(
            "no SPF record"
            + (
                ": add `v=spf1 -all` if the domain sends no mail."
                if not res["mx"]
                else "."
            )
        )
    elif spf[0].rstrip().endswith("+all"):
        findings.append("SPF ends in +all: anyone may send as this domain.")

    dmarc = [r for r in txt(f"_dmarc.{domain}") if r.lower().startswith("v=dmarc1")]
    res["dmarc"] = dmarc[0] if dmarc else None
    if not dmarc:
        findings.append(
            "no DMARC record: add `v=DMARC1; p=none; rua=mailto:...` and move to quarantine/reject."
        )
    elif "rua=" not in dmarc[0].replace(" ", "").lower() and res["mx"]:
        findings.append(
            "DMARC has no rua= address: nobody receives the reports that show who sends as this domain."
        )

    wildcard = txt(
        f"zz-no-such-selector-7q._domainkey.{domain}"
    )  # *._domainkey answers every selector
    with ThreadPoolExecutor(16) as pool:
        recs = dict(
            zip(
                selectors,
                pool.map(lambda s: txt(f"{s}._domainkey.{domain}"), selectors),
                strict=True,
            )
        )
    keys = []
    for sel, rs in recs.items():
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
    if not keys and res["mx"]:
        findings.append(
            f"no DKIM key under {len(selectors)} common selectors (custom selectors cannot be listed; check your provider)."
        )
    res["findings"] = findings
    return res


def main() -> int:
    ap = argparse.ArgumentParser(
        description=(__doc__ or "mail-auth-check").splitlines()[0]
    )
    ap.add_argument("domains", nargs="+")
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--selectors", help="comma-separated extra selectors to try")
    a = ap.parse_args()
    sels = SELECTORS + [s for s in (a.selectors or "").split(",") if s]
    results = [check(d.strip().lower().rstrip("."), sels) for d in a.domains]
    if a.json:
        print(json.dumps(results, indent=2))
    else:
        for r in results:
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
            if not r["findings"]:
                print("  ok: nothing to fix")
    if any(r["mx"] is None for r in results):
        return 2
    return 1 if any(r["findings"] for r in results) else 0


if __name__ == "__main__":
    sys.exit(main())
