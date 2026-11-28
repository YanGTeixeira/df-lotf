#!/bin/sh
# Simulador de balanceamento fora do DF (v0.17). Precisa de um Lua 5.3: usa $LUA, `lua5.3`, `lua` ou o binário
# compilado em ~/.cache/terra-media/lua53 (veja docs/desenvolvimento.md).
DIR=$(cd "$(dirname "$0")/.." && pwd)
LUA_BIN=${LUA:-}
[ -z "$LUA_BIN" ] && command -v lua5.3 >/dev/null && LUA_BIN=lua5.3
[ -z "$LUA_BIN" ] && [ -x "$HOME/.cache/terra-media/lua53" ] && LUA_BIN="$HOME/.cache/terra-media/lua53"
[ -z "$LUA_BIN" ] && command -v lua >/dev/null && LUA_BIN=lua
[ -z "$LUA_BIN" ] && { echo "Lua 5.3 não encontrado (defina LUA=...)"; exit 1; }
exec "$LUA_BIN" "$DIR/ferramentas/balanceamento.lua" "$@"
