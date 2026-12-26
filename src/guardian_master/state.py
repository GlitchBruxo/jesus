"""
Estado compartilhado entre o processo de serviço (loop de rotação) e o
processo de menu (controle manual). Ambos leem/escrevem o mesmo arquivo,
então uma ação no menu reflete no serviço em até MONITOR_SECONDS segundos,
sem precisar de IPC.
"""

from __future__ import annotations

import json
from typing import Literal

from . import config

State = Literal["RUNNING", "PAUSED"]

_DEFAULT = {"state": "RUNNING"}


def _read() -> dict:
    if not config.STATE_FILE.exists():
        return dict(_DEFAULT)
    try:
        return json.loads(config.STATE_FILE.read_text(encoding="utf-8"))
    except (json.JSONDecodeError, OSError):
        return dict(_DEFAULT)


def _write(data: dict) -> None:
    config.ensure_directories()
    config.STATE_FILE.write_text(json.dumps(data), encoding="utf-8")


def get_state() -> State:
    value = _read().get("state", "RUNNING")
    return value if value in ("RUNNING", "PAUSED") else "RUNNING"


def set_state(value: State) -> None:
    data = _read()
    data["state"] = value
    _write(data)
