"""Senha local: PBKDF2 com salt (nunca guardada em texto)."""
import hashlib
import hmac
import os


def _derive(password, salt):
    return hashlib.pbkdf2_hmac("sha256", password.encode(), salt, 600_000)


def hash_password(password):
    salt = os.urandom(16)
    return f"{salt.hex()}:{_derive(password, salt).hex()}"


def verify(password, stored):
    salt, digest = stored.split(":")
    return hmac.compare_digest(_derive(password, bytes.fromhex(salt)).hex(), digest)
