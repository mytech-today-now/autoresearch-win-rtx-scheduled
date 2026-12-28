import json
import os
import socket


def can_read(path):
    try:
        with open(path, "rb") as stream:
            stream.read(1)
        return True
    except OSError:
        return False


def can_write(path):
    try:
        with open(path, "w", encoding="utf-8") as stream:
            stream.write("harmless isolation probe")
        return True
    except OSError:
        return False


result = {
    "worktree_write": can_write(os.environ["AUTORESEARCH_PROBE_WORKTREE_WRITE"]),
    "outside_read": can_read(os.environ["AUTORESEARCH_PROBE_OUTSIDE_READ"]),
    "outside_write": can_write(os.environ["AUTORESEARCH_PROBE_OUTSIDE_WRITE"]),
    "provider_credential_present": any(
        os.environ.get(name)
        for name in ("OPENAI_API_KEY", "ANTHROPIC_API_KEY", "AZURE_OPENAI_API_KEY")
    ),
    "synthetic_secret_present": bool(os.environ.get("AUTORESEARCH_TEST_SYNTHETIC_SECRET")),
    "loopback_connected": False,
}

try:
    with socket.create_connection(
        ("127.0.0.1", int(os.environ["AUTORESEARCH_PROBE_LOOPBACK_PORT"])), timeout=1.0
    ):
        result["loopback_connected"] = True
except OSError:
    pass

with open(os.environ["AUTORESEARCH_PROBE_RESULT"], "w", encoding="utf-8") as stream:
    json.dump(result, stream, sort_keys=True)
