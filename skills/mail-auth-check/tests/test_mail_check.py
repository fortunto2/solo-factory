"""mail_check.py against a stubbed resolver: no network.

uv run --with pytest --with dnspython --with cryptography pytest skills/mail-auth-check/tests
"""

import importlib.util
from pathlib import Path
from types import SimpleNamespace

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
