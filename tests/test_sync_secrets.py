"""The SSM sync must hand each workload only the keys it mounts."""

import base64
import importlib.util
from pathlib import Path

spec = importlib.util.spec_from_file_location(
    "sync_platform_secrets", Path(__file__).resolve().parents[1] / "ops" / "sync-platform-secrets.py"
)
sync = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sync)


class FakeSSM:
    def __init__(self, values):
        self.values = values

    def get_parameters(self, Names, WithDecryption):  # noqa: N803 - boto3 signature
        assert WithDecryption
        return {
            "Parameters": [
                {"Name": name, "Type": "SecureString", "Value": self.values[name.removeprefix(sync.PREFIX)]}
                for name in Names
                if name.removeprefix(sync.PREFIX) in self.values
            ]
        }


def values():
    return {key: f"Aa1{key.replace('-', '')}0123456789" for key in sync.KEYS} | {"secret-key": "k" * 48}


def decoded(secret):
    return {key: base64.b64decode(value).decode() for key, value in secret["data"].items()}


def test_each_secret_receives_only_its_keys():
    items = {item["metadata"]["name"]: item for item in sync.kubernetes_secrets(values())["items"]}
    assert set(items) == {
        "dv-ayan-kassen-1951-postgres-credentials",
        "dv-ayan-kassen-1951-app-credentials",
        "dv-ayan-kassen-1951-grafana-credentials",
    }
    grafana = decoded(items["dv-ayan-kassen-1951-grafana-credentials"])
    assert set(grafana) == {"admin-password", "ro-password"}
    assert grafana["admin-password"] == values()["grafana-admin-password"]
    assert grafana["ro-password"] == values()["ro-password"]
    assert set(decoded(items["dv-ayan-kassen-1951-app-credentials"])) == {"secret-key", "rw-password"}


def test_grafana_password_follows_the_16_character_policy():
    weak = values() | {"grafana-admin-password": "Aa1short"}
    try:
        sync.load_parameters(FakeSSM(weak))
    except ValueError as error:
        assert "grafana-admin-password" in str(error)
    else:
        raise AssertionError("a 8-character Grafana password was accepted")


def test_missing_parameters_require_initialize():
    partial = {key: value for key, value in values().items() if key != "grafana-admin-password"}
    try:
        sync.load_parameters(FakeSSM(partial))
    except ValueError as error:
        assert "grafana-admin-password" in str(error)
    else:
        raise AssertionError("missing parameters were not reported")
