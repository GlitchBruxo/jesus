"""Remove restos das versões anteriores (só o que elas mesmas criaram)."""
import os
import shutil
import subprocess
import winreg
from pathlib import Path

from . import lock
from .logger_setup import get_logger

log = get_logger(__name__)
RUN_KEY = r"Software\Microsoft\Windows\CurrentVersion\Run"


def _run(*args):
    subprocess.run(args, capture_output=True, check=False,
                   creationflags=subprocess.CREATE_NO_WINDOW)


def remove_old_versions():
    for task in ("JesusWallpaperGuardian", "JesusGuardianService"):
        _run("schtasks", "/End", "/TN", task)
        _run("schtasks", "/Delete", "/TN", task, "/F")
    for exe in ("JesusGuardian.exe", "JesusGuardianService.exe"):
        _run("taskkill", "/F", "/IM", exe)
    # a versão .ps1 roda dentro de um powershell.exe
    _run("powershell", "-NoProfile", "-Command",
         "Get-CimInstance Win32_Process -Filter \"Name='powershell.exe'\" | "
         "Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -like '*JesusWallpaperGuardian*' } | "
         "ForEach-Object { Stop-Process -Id $_.ProcessId -Force }")
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, RUN_KEY, 0, winreg.KEY_SET_VALUE) as key:
            winreg.DeleteValue(key, "JesusGuardian")
    except OSError:
        pass
    lock.set_wallpaper_lock(False)  # limpa a política antiga

    local = Path(os.environ["LOCALAPPDATA"])
    for folder in ("JesusWallpaperGuardian", "JesusGuardian", r"Programs\JesusGuardian"):
        shutil.rmtree(local / folder, ignore_errors=True)
    link = Path(os.environ["APPDATA"]) / r"Microsoft\Windows\Start Menu\Programs\Jesus Guardian.lnk"
    link.unlink(missing_ok=True)
    log.info("Limpeza de versões anteriores concluída.")
