"""Logging em arquivo único, com rotação simples por tamanho."""

from __future__ import annotations

import logging
import logging.handlers

from . import config


def get_logger(name: str) -> logging.Logger:
    config.ensure_directories()

    logger = logging.getLogger(name)
    if logger.handlers:
        return logger  # já configurado

    logger.setLevel(logging.INFO)

    handler = logging.handlers.RotatingFileHandler(
        config.LOG_FILE,
        maxBytes=2_000_000,
        backupCount=3,
        encoding="utf-8",
    )
    handler.setFormatter(
        logging.Formatter("[%(asctime)s] %(levelname)s %(message)s", "%Y-%m-%d %H:%M:%S")
    )
    logger.addHandler(handler)
    return logger
