#!/usr/bin/env bash
# Настройка Helix (hx) + Rust на Debian 12/13:
# темы, tree-sitter грамматики (подсветка), rust-analyzer, автоформатирование.
#
# По умолчанию тулчейн ставится через rustup + пакет hx из apt (нужен
# репозиторий trixie, где есть готовый hx; грамматики докачиваются и
# собираются на месте, т.к. в apt-пакете hx их нет).
#
# На "тонких" машинах (например, удалённый сервер, куда нужно только
# зайти в Helix и посмотреть/поправить код) — флаг --apt-rust:
# cargo/rustc/rustfmt берутся из apt (есть в чистом bookworm), а hx и
# rust-analyzer, которых в Debian 12 нет вообще ни в main, ни в
# backports, скачиваются как готовые бинарники с GitHub releases.
# Официальный релиз hx уже содержит собранные грамматики — gcc не нужен.
#
# Использование:
#   ./helix-setup.sh                     # rustup + apt hx (по умолчанию, нужен trixie)
#   ./helix-setup.sh --apt-rust          # apt cargo/rustc/rustfmt + hx/rust-analyzer с GitHub
#   ./helix-setup.sh --host acer         # скопировать скрипт+шаблон на acer по ssh и там же запустить
#   ./helix-setup.sh --host acer --apt-rust
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
CONFIG_TEMPLATE="$SCRIPT_DIR/helix-config-template"

log() { printf '\n\033[1;32m==>\033[0m %s\n' "$1"; }

REMOTE_HOST=""
ARGS=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --host)
            REMOTE_HOST="${2:?--host требует значение (ssh-host)}"
            shift 2
            ;;
        --host=*)
            REMOTE_HOST="${1#--host=}"
            shift
            ;;
        *)
            ARGS+=("$1")
            shift
            ;;
    esac
done

if [[ -n "$REMOTE_HOST" ]]; then
    log "Копирую $SCRIPT_NAME и helix-config-template на $REMOTE_HOST и запускаю там"
    REMOTE_DIR=$(ssh "$REMOTE_HOST" mktemp -d)
    scp -q "$SCRIPT_DIR/$SCRIPT_NAME" "$CONFIG_TEMPLATE" "$REMOTE_HOST:$REMOTE_DIR/"
    set +e
    ssh -t "$REMOTE_HOST" "chmod +x '$REMOTE_DIR/$SCRIPT_NAME' && '$REMOTE_DIR/$SCRIPT_NAME' ${ARGS[*]}"
    rc=$?
    set -e
    ssh "$REMOTE_HOST" rm -rf "$REMOTE_DIR"
    exit "$rc"
fi

set -- "${ARGS[@]}"

USE_APT_RUST=0
if [[ "${1:-}" == "--apt-rust" ]]; then
    USE_APT_RUST=1
fi

detect_layout_reset_cmd() {
    # Команда, которую Helix будет дёргать на Esc, чтобы принудительно
    # переключить раскладку на английскую при выходе из insert mode.
    # KDE Plasma (X11 и Wayland): переключение через D-Bus-сервис kwin.
    if command -v qdbus6 >/dev/null 2>&1 \
        && qdbus6 org.kde.keyboard /Layouts org.kde.KeyboardLayouts.getLayout >/dev/null 2>&1; then
        echo "qdbus6 org.kde.keyboard /Layouts setLayout 0"
        return
    fi

    # Обычный X11 без DE-специфичного сервиса (LXQt/xfwm4, i3 и т.п.):
    # у setxkbmap есть побочный эффект — повторное применение той же
    # раскладки сбрасывает активную группу на первую в списке (us).
    # Значения берём из /etc/default/keyboard, чтобы не зависеть от
    # DISPLAY (скрипт может выполняться и по SSH без X-форвардинга).
    if [[ -r /etc/default/keyboard ]] && command -v setxkbmap >/dev/null 2>&1; then
        # shellcheck disable=SC1091
        source /etc/default/keyboard
        if [[ -n "${XKBLAYOUT:-}" ]]; then
            local cmd="setxkbmap"
            [[ -n "${XKBMODEL:-}" ]] && cmd="$cmd -model $XKBMODEL"
            cmd="$cmd -layout $XKBLAYOUT"
            [[ -n "${XKBVARIANT:-}" ]] && cmd="$cmd -variant $XKBVARIANT"
            if [[ -n "${XKBOPTIONS:-}" ]]; then
                local IFS=','
                for o in $XKBOPTIONS; do cmd="$cmd -option $o"; done
            fi
            echo "$cmd"
            return
        fi
    fi

    echo ""
}

gh_asset_url() {
    # gh_asset_url <owner/repo> <podstroka-v-imeni-faila>
    curl -fsSL "https://api.github.com/repos/$1/releases/latest" \
        | grep -oP '"browser_download_url": *"\K[^"]*'"$2" \
        | head -n1
}

if [[ "$USE_APT_RUST" -eq 1 ]]; then
    log "Устанавливаю пакеты: cargo, rustc, rustfmt, git, curl"
    sudo apt update
    sudo apt install -y cargo rustc rustfmt git curl

    log "Скачиваю Helix (prebuilt-релиз с готовыми грамматиками) с GitHub"
    HELIX_URL=$(gh_asset_url helix-editor/helix 'x86_64-linux\.tar\.xz')
    TMP_HX=$(mktemp -d)
    curl -fsSL "$HELIX_URL" -o "$TMP_HX/helix.tar.xz"
    tar xf "$TMP_HX/helix.tar.xz" -C "$TMP_HX"
    HELIX_SRC_DIR=$(find "$TMP_HX" -maxdepth 1 -mindepth 1 -type d -name 'helix-*')
    sudo rm -rf /opt/helix
    sudo mv "$HELIX_SRC_DIR" /opt/helix
    rm -rf "$TMP_HX"
    sudo tee /usr/local/bin/hx > /dev/null <<'WRAP'
#!/bin/sh
export HELIX_RUNTIME=/opt/helix/runtime
exec /opt/helix/hx "$@"
WRAP
    sudo chmod +x /usr/local/bin/hx

    log "Скачиваю rust-analyzer (prebuilt-бинарник) с GitHub"
    RA_URL=$(gh_asset_url rust-lang/rust-analyzer 'x86_64-unknown-linux-gnu\.gz')
    curl -fsSL "$RA_URL" | gunzip -c | sudo tee /usr/local/bin/rust-analyzer > /dev/null
    sudo chmod +x /usr/local/bin/rust-analyzer
else
    log "Устанавливаю пакеты: hx, gcc, git, curl"
    sudo apt update
    sudo apt install -y hx build-essential git curl

    if ! command -v rustup >/dev/null 2>&1; then
        log "Устанавливаю rustup + stable toolchain"
        curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --default-toolchain stable
        # shellcheck disable=SC1090
        source "$HOME/.cargo/env"
    fi

    log "Ставлю компоненты rust-analyzer и rustfmt"
    rustup component add rust-analyzer rustfmt
fi

log "Пишу конфиг Helix: ~/.config/helix/config.toml (из шаблона $CONFIG_TEMPLATE)"
mkdir -p "$HOME/.config/helix"

if [[ ! -f "$CONFIG_TEMPLATE" ]]; then
    echo "Не найден шаблон конфига: $CONFIG_TEMPLATE" >&2
    exit 1
fi

LAYOUT_RESET_CMD=$(detect_layout_reset_cmd)
if [[ -n "$LAYOUT_RESET_CMD" ]]; then
    log "Переключение раскладки на Esc / Alt+; / Alt+ж: $LAYOUT_RESET_CMD"
else
    log "Не нашёл способ переключения раскладки на этой машине — Esc/Alt+; будут просто выходить в normal mode"
    LAYOUT_RESET_CMD="true"
fi

sed "s|@@LAYOUT_RESET_CMD@@|$LAYOUT_RESET_CMD|g" "$CONFIG_TEMPLATE" > "$HOME/.config/helix/config.toml"

log "Пишу тему ~/.config/helix/themes/jetbrains_dark_layout.toml"
mkdir -p "$HOME/.config/helix/themes"
cat > "$HOME/.config/helix/themes/jetbrains_dark_layout.toml" <<'EOF'
# jetbrains_dark с курсором цвета №253 палитры терминала:
# в kitty скрипт kitty-layout-cursor делает его зелёным при раскладке ru.
inherits = "jetbrains_dark"

"ui.cursor.primary" = { fg = "#1e1f22", bg = "253" }
EOF

log "Пишу ~/.config/helix/languages.toml (rust-analyzer + auto-format)"
cat > "$HOME/.config/helix/languages.toml" <<'EOF'
[[language]]
name = "rust"
language-servers = ["rust-analyzer"]
auto-format = true
EOF

if [[ "$USE_APT_RUST" -eq 0 ]]; then
    log "Скачиваю и собираю tree-sitter грамматики (подсветка синтаксиса)"
    # fetch может частично падать на отдельных грамматиках (например,
    # gotmpl тянется по git-протоколу без токена) — это не критично,
    # поэтому не даём set -e оборвать скрипт до сборки остальных.
    # GIT_TERMINAL_PROMPT=0 — git не спрашивает логин GitHub, а просто падает.
    GIT_TERMINAL_PROMPT=0 hx --grammar fetch || true
    hx --grammar build || true
else
    log "Грамматики уже в составе prebuilt-релиза Helix, сборка не нужна"
fi

log "Готово. Проверка:"
hx --health rust || true

log "Устанавливаю Helix как дефолтный редактор системы"
# update-alternatives для /usr/bin/editor (используется systemctl, git, etc)
if [[ "$USE_APT_RUST" -eq 1 ]]; then
    sudo update-alternatives --install /usr/bin/editor editor /usr/local/bin/hx 100
else
    sudo update-alternatives --install /usr/bin/editor editor /usr/bin/hx 100
fi

# Экспортируем EDITOR, VISUAL и SYSTEMD_EDITOR для bash и zsh
for shell_rc in ~/.bashrc ~/.zshrc; do
    if [[ -f "$shell_rc" ]]; then
        if ! grep -q "export EDITOR=hx" "$shell_rc"; then
            cat >> "$shell_rc" <<'SHELL_RC'
export EDITOR=hx
export VISUAL=hx
export SYSTEMD_EDITOR=hx
SHELL_RC
            log "Добавил EDITOR/VISUAL/SYSTEMD_EDITOR=hx в $shell_rc"
        fi
    fi
done

# Разрешаем sudo пользоваться EDITOR и HELIX_RUNTIME переменными
log "Настраиваю sudo для использования EDITOR"
sudo tee /etc/sudoers.d/helix-editor > /dev/null <<'SUDOERS'
# Разрешить sudo пользоваться переменными для Helix
Defaults env_keep += "EDITOR HELIX_RUNTIME"
SUDOERS
sudo chmod 440 /etc/sudoers.d/helix-editor

cat <<'EOF'

Если что-то не встало с первого раза (например, парсер gotmpl в режиме
по умолчанию — не критично), можно перезапустить сборку:
    hx --grammar fetch && hx --grammar build

Проверить состояние языка/LSP:
    hx --health rust

Helix установлен как дефолтный редактор для:
  • systemctl edit       (использует update-alternatives)
  • git commit/rebase    (через EDITOR)
  • sudo visudo          (через EDITOR + /etc/sudoers.d/helix-editor)
  • Другие команды      (через EDITOR в ~/.bashrc и ~/.zshrc)

Для немедленного применения:
  export EDITOR=hx
EOF
