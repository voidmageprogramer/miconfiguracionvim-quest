# Vim + Neovim para Meta Quest (Termux)

Instala en una Meta Quest, dentro de [Termux](https://github.com/termux/termux-app):

- **Vim** con su `.vimrc` y plugins (vim-plug, coc.nvim, NERDTree, fzf, airline…)
- **Neovim** con LazyVim, preparado para **C/C++** (clangd, cmake, c-support) y **Go** (gopls, goimports, gofumpt, delve)
- Parsers de **Treesitter** para C, C++, Go, Lua, Bash, JSON, Markdown…
- **JetBrainsMono Nerd Font** como fuente de Termux (iconos)
- **[Oh my tmux](https://github.com/gpakosz/.tmux)**

## Instalación (sin PC)

En Termux, en la Quest:

```bash
pkg install -y git
git clone https://github.com/voidmageprogramer/miconfiguracionvim-quest.git
bash miconfiguracionvim-quest/install_quest.sh
```

Tarda bastante (compila las herramientas de Go y los parsers en la Quest).

**Mientras instala, lleva el visor puesto** o tapa el sensor de proximidad (entre los lentes). Si la Quest se suspende, Termux se para.

### Si aparece `[Process completed (signal 9)]`

Es Android cerrando Termux por tener demasiados procesos. El script ya va despacio para evitarlo, pero si pasa: pulsa Enter, vuelve a abrir Termux y relanza el mismo comando. Continúa donde se quedó.

Si pasa a menudo, se puede desactivar ese límite desde un PC con `adb` (ver abajo).

### Si falla `pkg update`

El mirror elegido no responde. Ejecuta `termux-change-repo`, elige otro y relanza el script.

## Instalación desde un PC con Windows (opcional, más rápida)

Desactiva el límite de procesos de Android por `adb`, copia la config por SSH y lanza el instalador.

1. En la Quest: activa el modo desarrollador y conéctala por USB al PC.
2. En Termux: `pkg install openssh`, `passwd`, `whoami` y `sshd`.
3. En el PC, en la carpeta del repo:
   ```powershell
   powershell -ExecutionPolicy Bypass -File .\preparar_quest.ps1 -Ip <IP de la Quest> -Usuario <salida de whoami>
   ```

## Uso

| Comando | Qué hace |
|---|---|
| `vim archivo` / `nvim archivo` | Editor |
| `tmux` | Multiplexor; prefijo `Ctrl+a` (o `Ctrl+b`) |
| `prefijo` + `e` | Editar `~/.config/tmux/tmux.conf.local` |
| `prefijo` + `m` | Activar/desactivar ratón en tmux |
| `termux-wake-unlock` | Liberar el wake-lock al terminar |

La guía de atajos de Vim está en `vimconfig/GUIA_VIM.md`.
