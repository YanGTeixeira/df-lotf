#!/usr/bin/env bash
# Copia o mod do repositório para as pastas de mods do DF no Windows (via WSL).
# - mods/terra_media                : versão "instalável" (aparece na lista de mods)
# - data/installed_mods/terra_media*: cópia que mundos já criados usam (scripts atualizam na hora)
# Variável DF_USER pode apontar para a pasta de dados do DF se for diferente.
set -euo pipefail

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
if [[ -z "${DF_USER:-}" ]]; then
    APPDATA_WIN="$(cmd.exe /c 'echo %APPDATA%' 2>/dev/null | tr -d '\r')"
    DF_USER="$(wslpath "$APPDATA_WIN")/Bay 12 Games/Dwarf Fortress"
fi

copiar() {
    # copia numa pasta temporária e troca de uma vez: o DF (que relê scripts a cada quadro na tela de título)
    # nunca vê um arquivo pela metade — senão ele guarda em cache um script vazio ou antigo
    local destino="$1"
    local tmp="${destino}.novo"
    rm -rf "$tmp"
    mkdir -p "$tmp"
    cp -r "$RAIZ/mod/." "$tmp/"
    rm -rf "$destino"
    mv "$tmp" "$destino"
    echo "copiado -> $destino"
}

copiar "$DF_USER/mods/terra_media"
shopt -s nullglob
for d in "$DF_USER/data/installed_mods/terra_media"*; do
    [[ "$d" == *.novo ]] && continue
    copiar "$d"
done

# se o DF estiver aberto, recarrega as definições de overlay (botões/indicadores)
DF_DIR="${DF_DIR:-/mnt/e/Games/Dwarf Fortress}"
if [[ -x "$DF_DIR/dfhack-run.exe" ]]; then
    (cd "$DF_DIR" && timeout 5 ./dfhack-run.exe lua "require('plugins.overlay').rescan()" >/dev/null 2>&1) \
        && echo "overlays recarregados" || true
fi
