"""Caminhos e configurações (salvas em %LOCALAPPDATA%\\GuardianMaster)."""
import json
import os
from dataclasses import asdict, dataclass
from pathlib import Path

APP_NAME = "GuardianMaster"
INSTALL_DIR = Path(os.environ.get("LOCALAPPDATA", str(Path.home()))) / APP_NAME  # dados
WALLPAPER_DIR = INSTALL_DIR / "wallpapers"
CONFIG_FILE = INSTALL_DIR / "config.json"
STATE_FILE = INSTALL_DIR / "state.json"
LOG_FILE = INSTALL_DIR / "guardian.log"
ZIP_FILE = INSTALL_DIR / "wall.zip"
REQUIRED_WALLPAPERS = ("wall1.png", "wall2.png")


@dataclass
class Settings:
    password_hash: str = ""
    discord_bot_token: str = ""
    owner_discord_id: int = 0
    webhook_url: str = ""
    wallpaper_zip_url: str = "https://raw.githubusercontent.com/GlitchBruxo/jesus/main/wall.zip"
    rotation_seconds: int = 300

    @classmethod
    def load(cls):
        if not CONFIG_FILE.exists():
            return cls()
        return cls(**json.loads(CONFIG_FILE.read_text(encoding="utf-8-sig")))

    def save(self):
        ensure_directories()
        CONFIG_FILE.write_text(json.dumps(asdict(self), indent=2), encoding="utf-8")


def ensure_directories():
    WALLPAPER_DIR.mkdir(parents=True, exist_ok=True)
