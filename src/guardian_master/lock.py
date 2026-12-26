"""Bloqueia/desbloqueia a troca manual do wallpaper pelo Windows."""

from __future__ import annotations

try:
    import winreg  # type: ignore
except ImportError:
    winreg = None  # type: ignore

_KEY_PATH = r"Software\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop"
_VALUE_NAME = "NoChangingWallPaper"


def set_wallpaper_lock(locked: bool) -> None:
    if winreg is None:
        return

    if locked:
        with winreg.CreateKey(winreg.HKEY_CURRENT_USER, _KEY_PATH) as key:
            winreg.SetValueEx(key, _VALUE_NAME, 0, winreg.REG_DWORD, 1)
    else:
        try:
            with winreg.OpenKey(
                winreg.HKEY_CURRENT_USER, _KEY_PATH, 0, winreg.KEY_SET_VALUE
            ) as key:
                winreg.DeleteValue(key, _VALUE_NAME)
        except OSError:
            pass  # já estava desbloqueado


def is_locked() -> bool:
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, _KEY_PATH) as key:
            return winreg.QueryValueEx(key, _VALUE_NAME)[0] == 1
    except OSError:
        return False
