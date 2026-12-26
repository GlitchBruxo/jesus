"""
Bot do Discord que controla o Guardian remotamente.

Todos os comandos checam se quem chamou é o owner_discord_id configurado
em config.json. Qualquer outra pessoa recebe "sem permissão", mesmo que
esteja no mesmo servidor do bot.
"""

from __future__ import annotations

import asyncio

import discord
from discord import app_commands

from . import lock, state, wallpaper
from .config import Settings
from .logger_setup import get_logger

log = get_logger(__name__)


def build_client(settings: Settings) -> discord.Client:
    intents = discord.Intents.default()
    client = discord.Client(intents=intents)
    tree = app_commands.CommandTree(client)

    def is_owner(interaction: discord.Interaction) -> bool:
        return interaction.user.id == settings.owner_discord_id

    async def deny(interaction: discord.Interaction) -> None:
        await interaction.response.send_message(
            "🚫 Você não tem permissão para usar este bot.", ephemeral=True
        )

    @client.event
    async def on_ready() -> None:
        log.info("Bot conectado como %s", client.user)
        await tree.sync()

    @tree.command(name="status", description="Mostra o status do Guardian")
    async def status_cmd(interaction: discord.Interaction) -> None:
        if not is_owner(interaction):
            return await deny(interaction)

        imgs = wallpaper.get_wallpapers()
        current = wallpaper.get_current_wallpaper()
        texto = (
            f"**Execução:** {state.get_state()}\n"
            f"**Imagens:** {len(imgs)}\n"
            f"**Wallpaper atual:** {current or 'desconhecido'}"
        )
        await interaction.response.send_message(texto, ephemeral=True)

    @tree.command(name="pause", description="Pausa a rotação de wallpapers")
    async def pause_cmd(interaction: discord.Interaction) -> None:
        if not is_owner(interaction):
            return await deny(interaction)
        state.set_state("PAUSED")
        await interaction.response.send_message("⏸️ Monitoramento pausado.")

    @tree.command(name="resume", description="Retoma a rotação de wallpapers")
    async def resume_cmd(interaction: discord.Interaction) -> None:
        if not is_owner(interaction):
            return await deny(interaction)
        state.set_state("RUNNING")
        await interaction.response.send_message("▶️ Monitoramento retomado.")

    @tree.command(name="lock", description="Bloqueia a troca manual do wallpaper")
    async def lock_cmd(interaction: discord.Interaction) -> None:
        if not is_owner(interaction):
            return await deny(interaction)
        lock.set_wallpaper_lock(True)
        await interaction.response.send_message("🔒 Troca manual de wallpaper bloqueada.")

    @tree.command(name="unlock", description="Libera a troca manual do wallpaper")
    async def unlock_cmd(interaction: discord.Interaction) -> None:
        if not is_owner(interaction):
            return await deny(interaction)
        lock.set_wallpaper_lock(False)
        await interaction.response.send_message("🔓 Troca manual de wallpaper liberada.")

    @tree.command(name="update", description="Baixa os wallpapers mais recentes")
    async def update_cmd(interaction: discord.Interaction) -> None:
        if not is_owner(interaction):
            return await deny(interaction)
        await interaction.response.defer()
        try:
            await asyncio.to_thread(wallpaper.download_wallpapers, settings.wallpaper_zip_url)
            await interaction.followup.send("🔄 Wallpapers atualizados.")
        except Exception as exc:  # noqa: BLE001
            log.warning("Erro ao atualizar wallpapers via bot: %s", exc)
            await interaction.followup.send(f"❌ Erro ao atualizar: {exc}")

    return client
