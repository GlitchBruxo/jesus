"""Notificações simples via webhook do Discord (sem precisar do bot online)."""

from __future__ import annotations

import requests

from .logger_setup import get_logger

log = get_logger(__name__)


def send(webhook_url: str, message: str) -> None:
    if not webhook_url:
        return
    try:
        requests.post(webhook_url, json={"content": message}, timeout=10)
    except requests.RequestException:
        log.warning("Falha ao enviar mensagem ao Discord (webhook).")
