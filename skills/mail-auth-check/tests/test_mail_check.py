"""mail_check.py against a stubbed resolver: no network.

uv run --with pytest --with dnspython --with cryptography pytest skills/mail-auth-check/tests
"""

import importlib.util
from pathlib import Path
from types import SimpleNamespace

import dns.exception
import dns.resolver
import pytest

SCRIPT = Path(__file__).parents[1] / "scripts/mail_check.py"
spec = importlib.util.spec_from_file_location("mail_check", SCRIPT)
mc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mc)


@pytest.fixture
def zone(monkeypatch):
    """records[(name, type)] is a list of strings, or an exception to raise."""
    records = {}

    def resolve(name, rdtype, lifetime=None):
        got = records.get((name, rdtype))
        if got is None:
            raise dns.resolver.NoAnswer
        if isinstance(got, Exception):
            raise got
        if rdtype == "MX":
            return [SimpleNamespace(exchange=x) for x in got]
        return [SimpleNamespace(strings=[x.encode()]) for x in got]

    monkeypatch.setattr(mc.dns.resolver, "resolve", resolve)
    return records


def parked(zone, spf="v=spf1 -all", domain="a.test"):
    zone[(domain, "TXT")] = [spf]
    zone[(f"_dmarc.{domain}", "TXT")] = ["v=DMARC1; p=reject"]


@pytest.mark.parametrize(
    "record", ["v=spf1 mx all", "v=spf1 +ALL", "v=spf1 +all exp=x.a.test"]
)
def test_bare_or_oddly_written_all_is_open(zone, record):
    parked(zone, record)
    assert mc.check("a.test", ["k1"])["findings"] == [
        "SPF ends in +all: anyone may send as this domain."
    ]


def test_the_first_all_term_decides(zone):
    parked(zone, "v=spf1 -all all")
    assert mc.check("a.test", ["k1"])["findings"] == []


def too_many(result):
    return any(f.startswith("SPF needs") for f in result["findings"])


def test_a_repeated_include_costs_every_time(zone):
    zone[("a.example", "TXT")] = ["v=spf1 include:n.example"]
    zone[("b.example", "TXT")] = ["v=spf1 include:n.example"]
    zone[("n.example", "TXT")] = ["v=spf1 a mx ptr -all"]
    parked(zone, "v=spf1 include:a.example include:b.example a mx -all")
    assert too_many(mc.check("a.test", []))


@pytest.mark.parametrize("target", ["a.test", "l.example"])
def test_an_include_loop_is_over_the_limit(zone, target):
    zone[("l.example", "TXT")] = ["v=spf1 include:l.example -all"]
    parked(zone, f"v=spf1 include:{target} -all")
    assert too_many(mc.check("a.test", []))


def test_a_parked_domain_with_null_mx_is_clean(zone, monkeypatch, capsys):
    parked(zone)
    zone[("a.test", "MX")] = ["."]
    monkeypatch.setattr(mc.sys, "argv", ["mail_check.py", "a.test"])
    assert mc.main() == 0
    assert "ok: nothing to fix" in capsys.readouterr().out


def run(monkeypatch, capsys, *domains, selectors="k1"):
    monkeypatch.setattr(mc, "SELECTORS", selectors.split(","))
    monkeypatch.setattr(mc.sys, "argv", ["mail_check.py", *domains])
    return mc.main(), capsys.readouterr().out


def test_one_selector_timeout_still_prints_the_report(zone, monkeypatch, capsys):
    parked(zone)
    zone[("k1._domainkey.a.test", "TXT")] = dns.exception.Timeout()
    code, out = run(monkeypatch, capsys, "a.test", selectors="k1,k2")
    assert code == 2
    assert "v=DMARC1; p=reject" in out
    assert "1 of 2 DKIM lookups failed" in out
    assert "ok: nothing to fix" not in out


@pytest.mark.parametrize(
    "key",
    [("a.test", "TXT"), ("a.test", "MX"), ("_dmarc.a.test", "TXT")],
)
def test_servfail_is_not_a_missing_record(zone, monkeypatch, capsys, key):
    parked(zone)
    parked(zone, domain="b.example")
    zone[key] = dns.resolver.NoNameservers()
    code, out = run(monkeypatch, capsys, "a.test", "b.example")
    assert code == 2
    assert "lookup failed, nothing checked" in out
    assert "no SPF record" not in out and "no DMARC record" not in out
    assert "ok: nothing to fix" in out  # b.example is still reported


def test_a_domain_that_does_not_exist_exits_2(zone, monkeypatch, capsys):
    zone[("a.test", "MX")] = dns.resolver.NXDOMAIN()
    code, out = run(monkeypatch, capsys, "a.test")
    assert code == 2
    assert "does not exist" in out


def test_a_failed_nested_include_is_not_a_clean_result(zone, monkeypatch, capsys):
    parked(zone, "v=spf1 include:n.example -all")
    zone[("n.example", "TXT")] = dns.exception.Timeout()
    code, out = run(monkeypatch, capsys, "a.test")
    assert code == 2
    assert "SPF lookup count not checked" in out
    assert "ok: nothing to fix" not in out
