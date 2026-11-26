#!/data/data/com.termux/files/usr/bin/bash
# =============================================================
#  Instalador para Meta Quest (Termux) - no necesita PC
#  Vim (vimconfig) + Neovim (LazyVim/lazyconfig) + Nerd Font + Oh my tmux
#
#  Uso (dentro de Termux en la Quest):
#      pkg install -y git
#      git clone https://github.com/<usuario>/<repo>.git
#      bash <repo>/install_quest.sh
#
#  Mientras instala, lleva el visor puesto (o tapa el sensor de
#  proximidad): si la Quest se suspende, Termux se para.
#
#  Se puede ejecutar varias veces: lo ya instalado se salta. Si Android
#  cierra Termux a mitad ("signal 9"), vuelve a abrirlo y relanza el script.
# =============================================================

set -eo pipefail
cd "$(dirname "$(readlink -f "$0")")"
SRC="$(pwd)"

GRN=$'\033[0;32m'; YLW=$'\033[1;33m'; RED=$'\033[0;31m'; BLU=$'\033[0;34m'; NC=$'\033[0m'
ok()   { echo -e "${GRN}[ OK ]${NC} $1"; }
info() { echo -e "${BLU}[>>>]${NC} $1"; }
warn() { echo -e "${YLW}[ !! ]${NC} $1"; }
die()  { echo -e "${RED}[FAIL]${NC} $1"; exit 1; }

# ---------- 0. Comprobaciones ----------
[ -n "$PREFIX" ] && [ -d "$PREFIX" ] || die "Esto hay que ejecutarlo dentro de Termux."
[ -d "$SRC/vimconfig" ] || die "No encuentro $SRC/vimconfig"
[ -d "$SRC/lazyconfig" ] || die "No encuentro $SRC/lazyconfig"
info "Arquitectura: $(uname -m)"
warn "Deja el visor puesto (o tapa el sensor de proximidad) hasta que termine."

# Termux no tiene /tmp: usamos $TMPDIR
export TMPDIR="${TMPDIR:-$PREFIX/tmp}"
mkdir -p "$TMPDIR"

# Evita que Android suspenda Termux mientras instala
command -v termux-wake-lock >/dev/null && termux-wake-lock || true

# Android 12+ mata Termux si tiene mas de 32 procesos hijos ("signal 9").
# Sin PC no se puede desactivar, asi que todo lo pesado va con poca concurrencia.
export GOFLAGS="-p=2"
export GOMAXPROCS=2
LAZY_CONCURRENCY=2
TS_JOBS=1

# ---------- 1. Recuperar una instalacion interrumpida ----------
export DEBIAN_FRONTEND=noninteractive
APT_OPTS=(-y -o Dpkg::Options::=--force-confnew -o Dpkg::Options::=--force-confdef)
if ! dpkg --audit >/dev/null 2>&1 || [ -n "$(dpkg --audit 2>/dev/null)" ]; then
  warn "Hay paquetes a medio instalar de un intento anterior: terminando de configurarlos..."
  dpkg --configure -a --force-confnew || true
  apt --fix-broken install "${APT_OPTS[@]}" || true
fi

# ---------- 2. Actualizar Termux COMPLETO antes de instalar ----------
# Si se instalan paquetes nuevos sobre un sistema a medio actualizar,
# las librerias quedan mezcladas y se rompen apt, curl, bash, node...
info "Actualizando Termux (puede tardar)..."
if ! pkg update "${APT_OPTS[@]}"; then
  die "No se pudo actualizar la lista de paquetes. Ejecuta 'termux-change-repo', elige otro mirror y vuelve a lanzar el script."
fi
pkg upgrade "${APT_OPTS[@]}" || die "Fallo 'pkg upgrade'. Vuelve a lanzar el script; si sigue fallando, ejecuta 'termux-change-repo'."
ok "Termux actualizado"

# ---------- 3. Paquetes ----------
info "Instalando paquetes..."
pkg install "${APT_OPTS[@]}" \
  git curl wget unzip tar \
  vim neovim \
  nodejs ripgrep fzf fd \
  clang cmake make \
  golang python perl \
  tree-sitter \
  tmux openssh
ok "Paquetes instalados"

check_tool() {  # nombre, comando de version
  command -v "$1" >/dev/null || die "Falta '$1' despues de instalar"
  "$@" >/dev/null 2>&1 || die "'$1' esta instalado pero no arranca (librerias rotas). Relanza el script."
}
check_tool vim --version;  check_tool nvim --version; check_tool git --version
check_tool node --version; check_tool rg --version;   check_tool fzf --version
check_tool fd --version;   check_tool clangd --version; check_tool go version
check_tool tree-sitter --version; check_tool perl -v; check_tool tmux -V
ok "Todas las herramientas arrancan"

# ---------- 4. Vim ----------
info "Configurando Vim..."
# El .vimrc enlaza a ~/vimconfig, asi que la carpeta tiene que vivir ahi
if [ "$(readlink -f "$SRC/vimconfig")" != "$(readlink -f "$HOME/vimconfig" 2>/dev/null)" ] \
   && ! diff -rq "$SRC/vimconfig" "$HOME/vimconfig" >/dev/null 2>&1; then
  [ -d "$HOME/vimconfig" ] && mv "$HOME/vimconfig" "$HOME/vimconfig.backup.$(date +%Y%m%d_%H%M%S)"
  cp -r "$SRC/vimconfig" "$HOME/vimconfig"
fi
if [ "$(readlink -f "$HOME/.vimrc" 2>/dev/null)" != "$HOME/vimconfig/.vimrc" ]; then
  if [ -e "$HOME/.vimrc" ] || [ -L "$HOME/.vimrc" ]; then
    mv "$HOME/.vimrc" "$HOME/.vimrc.backup.$(date +%Y%m%d_%H%M%S)"
  fi
  ln -sf "$HOME/vimconfig/.vimrc" "$HOME/.vimrc"
fi
mkdir -p "$HOME/.vim"/{undo,backup,swap,plugged,autoload}
[ -f "$HOME/.vim/autoload/plug.vim" ] || curl -fsSLo "$HOME/.vim/autoload/plug.vim" \
  https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim
# vim-plug necesita una terminal de verdad
if [ -t 0 ] && [ -t 1 ]; then
  vim +"PlugInstall --sync" +qa
else
  vim +"PlugInstall --sync" +qa </dev/tty >/dev/tty 2>&1 || warn "Abre 'vim' y ejecuta :PlugInstall"
fi
ok "Vim: $(ls "$HOME/.vim/plugged" | wc -l) plugins"

# ---------- 5. Neovim ----------
info "Configurando Neovim..."
NVIM_CFG="$HOME/.config/nvim"
NVIM_DATA="$HOME/.local/share/nvim"
mkdir -p "$HOME/.config" "$NVIM_DATA/lazy"
if [ -d "$NVIM_CFG" ] && ! diff -rq -x lazy-lock.json -x README.md "$SRC/lazyconfig" "$NVIM_CFG" >/dev/null 2>&1; then
  BK="$NVIM_CFG.backup.$(date +%Y%m%d_%H%M%S)"
  warn "Ya habia una config de Neovim distinta: la muevo a $BK"
  mv "$NVIM_CFG" "$BK"
fi
[ -d "$NVIM_CFG" ] || cp -r "$SRC/lazyconfig" "$NVIM_CFG"

# Plugin local c-support (lo usa lua/plugins/c-support.lua)
if [ ! -d "$NVIM_DATA/lazy/c-support/.git" ]; then
  rm -rf "$NVIM_DATA/lazy/c-support"
  git clone -q --depth 1 https://github.com/WolfgangMehner/c-support.git "$NVIM_DATA/lazy/c-support"
fi
[ -d "$HOME/.vim/c-support" ] || cp -r "$NVIM_DATA/lazy/c-support/c-support" "$HOME/.vim/c-support"

info "Descargando plugins de Neovim (de $LAZY_CONCURRENCY en $LAZY_CONCURRENCY)..."
for intento in 1 2 3; do
  # Borrar clones a medias de un intento anterior interrumpido
  for m in "$NVIM_DATA"/lazy/*.cloning; do
    [ -e "$m" ] && rm -rf "${m%.cloning}" "$m"
  done
  nvim --headless \
    -c "lua require('lazy.core.config').options.concurrency = $LAZY_CONCURRENCY" \
    "+Lazy! sync" +qa || true
  LEFT=$(find "$NVIM_DATA/lazy" -maxdepth 1 -name '*.cloning' | wc -l)
  [ "$LEFT" -eq 0 ] && break
  warn "Quedaron $LEFT plugins a medias, reintento ($intento/3)..."
done
[ "$LEFT" -eq 0 ] || die "No se pudieron bajar todos los plugins. Vuelve a lanzar el script."
ok "Neovim: $(ls -d "$NVIM_DATA"/lazy/*/ | wc -l) plugins"

info "Instalando herramientas de Go con Mason (compila en la Quest, tarda)..."
for t in gopls:gopls goimports:goimports gofumpt:gofumpt delve:dlv; do
  pkgname="${t%%:*}"; bin="${t#*:}"
  if [ ! -x "$NVIM_DATA/mason/bin/$bin" ]; then
    info "  $pkgname..."
    # De una en una; en modo headless :MasonInstall espera hasta terminar
    nvim --headless "+Lazy! load mason.nvim" "+MasonInstall $pkgname" +qa || true
  fi
  [ -x "$NVIM_DATA/mason/bin/$bin" ] || warn "Mason no instalo $pkgname (relanza el script)"
done
ok "Herramientas de Go listas"

info "Compilando parsers de Treesitter (de uno en uno)..."
TS_LUA="$TMPDIR/ts-install.lua"
cat > "$TS_LUA" <<EOF
require("lazy").load({ plugins = { "nvim-treesitter" } })
local ok, ts = pcall(require, "nvim-treesitter")
if ok and ts.install then
  ts.install({ "c", "cpp", "cmake", "make", "go", "gomod", "gosum", "gowork",
    "lua", "vim", "vimdoc", "bash", "json", "markdown", "markdown_inline",
    "query", "regex" }, { max_jobs = $TS_JOBS }):wait(1800000)
end
vim.cmd("qa!")
EOF
nvim --headless -c "luafile $TS_LUA" || true
rm -f "$TS_LUA"
ok "Treesitter: $(find "$NVIM_DATA/site/parser" -maxdepth 1 -name '*.so' 2>/dev/null | wc -l) parsers"

# ---------- 6. Nerd Font para Termux ----------
info "Instalando JetBrainsMono Nerd Font..."
mkdir -p "$HOME/.termux"
if [ ! -f "$HOME/.termux/.nerdfont-instalada" ]; then
  [ -f "$HOME/.termux/font.ttf" ] && mv "$HOME/.termux/font.ttf" "$HOME/.termux/font.ttf.backup"
  curl -fsSLo "$TMPDIR/JetBrainsMono.zip" \
    https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.zip
  unzip -o -q "$TMPDIR/JetBrainsMono.zip" "JetBrainsMonoNerdFontMono-Regular.ttf" -d "$TMPDIR"
  mv "$TMPDIR/JetBrainsMonoNerdFontMono-Regular.ttf" "$HOME/.termux/font.ttf"
  rm -f "$TMPDIR/JetBrainsMono.zip"
  touch "$HOME/.termux/.nerdfont-instalada"
  termux-reload-settings || true
fi
ok "Nerd Font instalada"

# ---------- 7. Oh my tmux ----------
info "Instalando Oh my tmux..."
OMT="$HOME/.local/share/tmux/oh-my-tmux"
if [ -d "$OMT/.git" ]; then
  git -C "$OMT" pull -q || warn "No se pudo actualizar Oh my tmux"
else
  rm -rf "$OMT"
  git clone -q --single-branch https://github.com/gpakosz/.tmux.git "$OMT"
fi
mkdir -p "$HOME/.config/tmux"
ln -sf "$OMT/.tmux.conf" "$HOME/.config/tmux/tmux.conf"
[ -f "$HOME/.config/tmux/tmux.conf.local" ] || cp "$OMT/.tmux.conf.local" "$HOME/.config/tmux/tmux.conf.local"
ok "Oh my tmux instalado"

# ---------- Resumen ----------
echo
ok "Instalacion terminada"
echo "  vim archivo.go   /   nvim archivo.c   /   tmux"
echo "  Ajustes de tmux: ~/.config/tmux/tmux.conf.local (prefijo + e)"
echo "  Para liberar el wake-lock: termux-wake-unlock"
