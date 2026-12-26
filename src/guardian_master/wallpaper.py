"""Download, listagem e aplicação de wallpapers no Windows."""

from __future__ import annotations

import ctypes
import shutil
import tempfile
import uuid
import zipfile
from pathlib import Path
from typing import List

import requests

from . import config

SPI_SETDESKWALLPAPER = 20
SPIF_UPDATEINIFILE_SENDCHANGE = 3

try:
    import winreg  # type: ignore
except ImportError:  # não estamos no Windows (ex.: durante desenvolvimento)
    winreg = None  # type: ignore


def get_wallpapers() -> List[Path]:
    if not config.WALLPAPER_DIR.exists():
        return []
    found = {p.name: p for p in config.WALLPAPER_DIR.glob("*.png")}
    return [found[name] for name in config.REQUIRED_WALLPAPERS if name in found]


def download_wallpapers(zip_url: str) -> None:
    config.ensure_directories()

    response = requests.get(zip_url, timeout=30)
    response.raise_for_status()
    config.ZIP_FILE.write_bytes(response.content)

    tmp_dir = Path(tempfile.gettempdir()) / f"guardianmaster_{uuid.uuid4().hex}"
    tmp_dir.mkdir(parents=True, exist_ok=True)

    try:
        with zipfile.ZipFile(config.ZIP_FILE) as zf:
            zf.extractall(tmp_dir)

        found = {p.name: p for p in tmp_dir.rglob("*") if p.is_file()}

        for required in config.REQUIRED_WALLPAPERS:
            if required not in found:
                raise FileNotFoundError(f"Arquivo {required} não encontrado em wall.zip.")
            shutil.copy2(found[required], config.WALLPAPER_DIR / required)
    finally:
        shutil.rmtree(tmp_dir, ignore_errors=True)


def get_current_wallpaper() -> str:
    if winreg is None:
        return ""
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Control Panel\Desktop") as key:
            value, _ = winreg.QueryValueEx(key, "WallPaper")
            return value
    except OSError:
        return ""


def set_wallpaper(path: Path) -> None:
    if not path.is_file():
        raise FileNotFoundError(f"Imagem não encontrada: {path}")

    result = ctypes.windll.user32.SystemParametersInfoW(  # type: ignore[attr-defined]
        SPI_SETDESKWALLPAPER,
        0,
        str(path),
        SPIF_UPDATEINIFILE_SENDCHANGE,
    )
    if not result:
        raise OSError("O Windows não conseguiu aplicar o wallpaper.")
