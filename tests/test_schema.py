import pytest

from forevercompanion_data.schema import Provenance


def _prov(**over):
    base = dict(
        source="test",
        source_url="https://example.invalid",
        retrieved="2026-12-01",
        client_build="1.60.1.71139",
        phase="pre-raid",
        confidence="HIGH_CONFIDENCE",
        licence="MIT",
    )
    base.update(over)
    return Provenance(**base)


def test_envelope_round_trips():
    assert _prov().as_dict()["client_build"] == "1.60.1.71139"


def test_unknown_confidence_is_rejected():
    with pytest.raises(ValueError, match="unknown confidence"):
        _prov(confidence="PROBABLY_FINE")


@pytest.mark.parametrize(
    "field", ["source", "source_url", "retrieved", "client_build", "phase", "licence"]
)
def test_empty_envelope_field_is_rejected(field):
    with pytest.raises(ValueError, match=field):
        _prov(**{field: ""})
