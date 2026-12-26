"""App de bandeja: rotação, bot do Discord, ícone e janelas."""
import asyncio
import ctypes
import os
import queue
import sys
import threading
import time
import tkinter as tk
import winreg
from tkinter import messagebox, simpledialog

import pystray
from PIL import Image, ImageDraw

from . import cleanup, config, discord_bot, discord_notify, lock, security, state, wallpaper
from .logger_setup import get_logger

log = get_logger(__name__)
RUN_KEY = r"Software\Microsoft\Windows\CurrentVersion\Run"


def monitor(settings, stop):
    last_time, index, applied, failing = None, -1, None, False
    while not stop.is_set():
        try:
            if state.get_state() == "RUNNING":
                images = wallpaper.get_wallpapers()
                if len(images) < 2:
                    wallpaper.download_wallpapers(settings.wallpaper_zip_url)
                    images = wallpaper.get_wallpapers()
                if last_time is None or time.monotonic() - last_time >= settings.rotation_seconds:
                    index = (index + 1) % len(images)
                    applied, last_time = images[index], time.monotonic()
                    wallpaper.set_wallpaper(applied)
                elif wallpaper.get_current_wallpaper() != str(applied):
                    wallpaper.set_wallpaper(applied)
            failing = False
        except Exception as exc:
            if not failing:  # avisa só uma vez, sem spam
                log.error("Erro no monitoramento: %s", exc)
                discord_notify.send(settings.webhook_url, "⚠️ Erro no monitoramento.")
            failing = True
        stop.wait(5)


def run_bot(settings):
    try:
        async def start():
            async with discord_bot.build_client(settings) as client:
                await client.start(settings.discord_bot_token)
        asyncio.run(start())
    except Exception as exc:  # o resto do app continua funcionando
        log.error("Bot do Discord parou: %s", exc)


def set_autostart(enabled):
    with winreg.OpenKey(winreg.HKEY_CURRENT_USER, RUN_KEY, 0, winreg.KEY_SET_VALUE) as key:
        if enabled:
            winreg.SetValueEx(key, config.APP_NAME, 0, winreg.REG_SZ, f'"{sys.executable}"')
        else:
            try:
                winreg.DeleteValue(key, config.APP_NAME)
            except FileNotFoundError:
                pass


def has_autostart():
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, RUN_KEY) as key:
            winreg.QueryValueEx(key, config.APP_NAME)
        return True
    except FileNotFoundError:
        return False


def ask(prompt):
    return simpledialog.askstring("GuardianMaster", prompt, show="*")


def create_password(settings):
    while True:
        first = ask("Crie uma senha (mínimo 6 caracteres):")
        if first is None:
            return False
        if len(first) >= 6 and first == ask("Repita a senha:"):
            settings.password_hash = security.hash_password(first)
            settings.save()
            return True
        messagebox.showerror("Senha", "Senha curta ou diferente. Tente de novo.")


def ask_parameters(settings):
    """Pergunta os parâmetros na primeira execução (todos opcionais)."""
    def text(prompt, **kw):
        return (simpledialog.askstring("GuardianMaster", prompt, **kw) or "").strip()

    settings.webhook_url = text("Webhook do Discord (opcional):")
    settings.discord_bot_token = text("Token do bot do Discord (opcional):", show="*")
    if settings.discord_bot_token:
        owner = text("Seu ID do Discord (só números):")
        settings.owner_discord_id = int(owner) if owner.isdigit() else 0
    settings.save()


def unlocked(settings):
    entered = ask("Digite sua senha:")
    if entered is None:
        return False
    if security.verify(entered, settings.password_hash):
        return True
    messagebox.showerror("Senha", "Senha incorreta.")
    return False


def settings_window(root, settings):
    win = tk.Toplevel(root)
    win.title("Configurações")
    fields = [("Token do bot", "discord_bot_token"), ("Seu ID do Discord", "owner_discord_id"),
              ("Webhook (opcional)", "webhook_url"), ("URL do wall.zip", "wallpaper_zip_url"),
              ("Intervalo (segundos)", "rotation_seconds")]
    entries = {}
    for row, (label, name) in enumerate(fields):
        tk.Label(win, text=label).grid(row=row, column=0, sticky="w", padx=8, pady=4)
        entry = tk.Entry(win, width=50, show="*" if "token" in name else "")
        entry.insert(0, str(getattr(settings, name)))
        entry.grid(row=row, column=1, padx=8)
        entries[name] = entry
    locked = tk.BooleanVar(win, lock.is_locked())
    auto = tk.BooleanVar(win, has_autostart())
    tk.Checkbutton(win, text="Bloquear troca de wallpaper", variable=locked).grid(row=5, column=1, sticky="w")
    tk.Checkbutton(win, text="Iniciar com o Windows", variable=auto).grid(row=6, column=1, sticky="w")

    def save():
        values = {n: e.get().strip() for n, e in entries.items()}
        try:
            values["owner_discord_id"] = int(values["owner_discord_id"] or 0)
            values["rotation_seconds"] = max(10, int(values["rotation_seconds"]))
        except ValueError:
            return messagebox.showerror("Erro", "ID e intervalo precisam ser números.", parent=win)
        for name, value in values.items():
            setattr(settings, name, value)
        settings.save()
        lock.set_wallpaper_lock(locked.get())
        set_autostart(auto.get())
        messagebox.showinfo("Salvo", "Se mudou o token, saia e abra o programa de novo.", parent=win)
        win.destroy()

    tk.Button(win, text="Trocar senha", command=lambda: create_password(settings)).grid(row=7, column=0, pady=8)
    tk.Button(win, text="Salvar", command=save).grid(row=7, column=1, pady=8)


def main():
    ctypes.windll.kernel32.CreateMutexW(None, False, "GuardianMasterMutex")
    if ctypes.windll.kernel32.GetLastError() == 183:  # já está aberto
        return
    config.ensure_directories()
    settings = config.Settings.load()
    root = tk.Tk()
    root.withdraw()
    first_run = not settings.password_hash
    if first_run:
        if not create_password(settings):
            return
        cleanup.remove_old_versions()
        ask_parameters(settings)
        set_autostart(True)

    stop, actions = threading.Event(), queue.Queue()
    threading.Thread(target=monitor, args=(settings, stop), daemon=True).start()
    if settings.discord_bot_token:
        threading.Thread(target=run_bot, args=(settings,), daemon=True).start()

    def toggle():
        if unlocked(settings):
            state.set_state("PAUSED" if state.get_state() == "RUNNING" else "RUNNING")

    def update():
        threading.Thread(target=safe_download, daemon=True).start()

    def safe_download():
        try:
            wallpaper.download_wallpapers(settings.wallpaper_zip_url)
        except Exception as exc:
            log.error("Erro ao atualizar: %s", exc)

    def configure():
        if unlocked(settings):
            settings_window(root, settings)

    def quit_app():
        if unlocked(settings):
            stop.set()
            icon.stop()
            root.quit()

    def item(text, action, **kw):
        return pystray.MenuItem(text, lambda: actions.put(action), **kw)

    image = Image.new("RGB", (64, 64), "#2b2d42")
    draw = ImageDraw.Draw(image)
    draw.rectangle((28, 10, 36, 54), fill="white")
    draw.rectangle((16, 20, 48, 28), fill="white")
    icon = pystray.Icon(config.APP_NAME, image, "GuardianMaster", pystray.Menu(
        item("Pausar / Retomar", toggle),
        item("Atualizar wallpapers", update),
        item("Configurações", configure, default=True),
        item("Abrir log", lambda: os.startfile(config.LOG_FILE)),
        item("Sair", quit_app),
    ))
    icon.run_detached()

    def poll():  # tkinter só pode ser usado na thread principal
        while not actions.empty():
            actions.get()()
        root.after(200, poll)

    poll()
    root.mainloop()
