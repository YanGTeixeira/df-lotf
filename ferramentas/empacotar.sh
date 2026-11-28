#!/usr/bin/env bash
# Monta o pacote de lançamento do mod (v1.0): dist/terra-media.zip
#
# O zip tem uma pasta só, terra_media/, que o jogador copia para a pasta mods/ do DF, mais LEIA-ME.txt,
# README.txt e LICENSE. Os PNGs de mod/graphics/images (gerados por gerar_graficos.py a partir do DF instalado;
# fora do git) entram no zip: confira que eles existem antes de publicar.
#
# Uso: ferramentas/empacotar.sh            -> dist/terra-media.zip (nome fixo: o link "baixar" do site aponta
#                                             para releases/latest/download/terra-media.zip)
set -euo pipefail

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
DIST="$RAIZ/dist"
VERSAO="$(sed -n 's/^\[DISPLAYED_VERSION:\(.*\)\]$/\1/p' "$RAIZ/mod/info.txt")"
PROTOCOLO="$(sed -n "s/^VERSAO_MOD = '\([^']*\)'.*/\1/p" "$RAIZ/mod/scripts_modinstalled/internal/terra-media/protocolo.lua")"

erro() { echo "ERRO: $*" >&2; exit 1; }

[[ -n "$VERSAO" ]] || erro "DISPLAYED_VERSION não encontrado em mod/info.txt"
[[ "$VERSAO" == "$PROTOCOLO" ]] || erro "versão do info.txt ($VERSAO) difere de VERSAO_MOD do protocolo ($PROTOCOLO)"

# gráficos: cada imagem citada nos .txt de mod/graphics precisa existir
faltando=0
while read -r img; do
    [[ -f "$RAIZ/mod/graphics/$img" ]] || { echo "falta mod/graphics/$img" >&2; faltando=1; }
done < <(grep -ohE 'images/[A-Za-z0-9_./-]+\.png' "$RAIZ"/mod/graphics/*.txt | sort -u)
[[ $faltando == 0 ]] || erro "rode python3 ferramentas/gerar_graficos.py antes de empacotar"

# catálogos de idioma iguais e sem textos fixos
python3 "$RAIZ/ferramentas/verificar_idiomas.py" >/dev/null || erro "verificar_idiomas.py acusou problemas"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/terra_media"
cp -r "$RAIZ/mod/." "$TMP/terra_media/"
find "$TMP" -name '__pycache__' -prune -exec rm -rf {} +
find "$TMP" \( -name '*.log' -o -name '*.novo' -o -name '.DS_Store' \) -delete

cp "$RAIZ/LICENSE" "$TMP/LICENSE.txt"
cat > "$TMP/LEIA-ME.txt" <<EOF
Terra-média: Reinos $VERSAO — mod para Dwarf Fortress (requer DFHack)

INSTALAR
1. Instale o DFHack da mesma versão do seu Dwarf Fortress (Steam: "DFHack" na loja, gratuito).
2. Copie a pasta terra_media para a pasta mods do DF:
     Windows: %APPDATA%\\Bay 12 Games\\Dwarf Fortress\\mods\\
     (modo portátil: a pasta mods dentro da pasta do jogo)
3. Abra o DF. Na tela de título aparece o botão "Jogar: sozinho ou em rede".

Guia completo, como jogar e multiplayer: https://yangteixeira.github.io/df-lotf/
Código e problemas: https://github.com/YanGTeixeira/df-lotf

Projeto de fã, sem fins lucrativos. Não é afiliado à Tolkien Estate, à Middle-earth Enterprises
nem à Bay 12 Games. Código e arte do mod sob a licença MIT (LICENSE.txt).
EOF
cat > "$TMP/README.txt" <<EOF
Middle-earth: Realms $VERSAO — a Dwarf Fortress mod (requires DFHack)

INSTALL
1. Install DFHack matching your Dwarf Fortress version (Steam: "DFHack" in the store, free).
2. Copy the terra_media folder into DF's mods folder:
     Windows: %APPDATA%\\Bay 12 Games\\Dwarf Fortress\\mods\\
     (portable mode: the mods folder inside the game folder)
3. Start DF. The title screen shows a "Play: solo or online" button.

Full guide, how to play and multiplayer: https://yangteixeira.github.io/df-lotf/en/
Source and issues: https://github.com/YanGTeixeira/df-lotf

Non-profit fan project. Not affiliated with the Tolkien Estate, Middle-earth Enterprises
or Bay 12 Games. Mod code and art under the MIT license (LICENSE.txt).
EOF
# quebras de linha do Windows nos .txt da raiz (o Bloco de Notas antigo mostra tudo numa linha sem elas)
for f in "$TMP"/LEIA-ME.txt "$TMP"/README.txt "$TMP"/LICENSE.txt; do sed -i 's/$/\r/' "$f"; done

mkdir -p "$DIST"
rm -f "$DIST/terra-media.zip"
(cd "$TMP" && python3 - "$DIST/terra-media.zip" <<'PY'
import os, sys, zipfile
with zipfile.ZipFile(sys.argv[1], 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
    for raiz, pastas, arquivos in os.walk('.'):
        pastas.sort()
        for a in sorted(arquivos):
            caminho = os.path.join(raiz, a)[2:]
            z.write(caminho, caminho)
PY
)
echo "pacote: $DIST/terra-media.zip (versão $VERSAO, $(du -h "$DIST/terra-media.zip" | cut -f1))"
