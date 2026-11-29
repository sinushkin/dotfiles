#!/usr/bin/env bash
# Настройка новой машины (Debian 12/13): kitty, Helix и superfile.
#
#   curl -fsSL https://raw.githubusercontent.com/sinushkin/dotfiles/main/setup.sh | bash
#
#   ./setup.sh                      # всё
#   ./setup.sh kitty                # только kitty
#   ./setup.sh helix                # только Helix
#   ./setup.sh superfile            # только superfile
#   ./setup.sh helix --apt-rust     # Debian 12 и "тонкие" машины
#   ./setup.sh --apt-rust           # всё, Helix в режиме --apt-rust
set -euo pipefail

REPO_URL="https://github.com/sinushkin/dotfiles.git"
CLONE_DIR="$HOME/dotfiles"
SPF_VERSION="v1.6.1"
STAMP=$(date +%Y%m%d-%H%M%S)

log() { printf '\n\033[1;32m==>\033[0m %s\n' "$1"; }

# Копия существующего файла рядом, если он отличается от нового.
backup() {
    local target=$1 new=$2
    if [[ -f $target ]] && ! cmp -s "$target" "$new"; then
        cp -p "$target" "$target.bak-$STAMP"
        log "Прежний файл сохранён: $target.bak-$STAMP"
    fi
}

install_file() {
    local src=$1 dst=$2 mode=${3:-644}
    backup "$dst" "$src"
    install -D -m "$mode" "$src" "$dst"
}

# Скрипт запущен через curl, рядом нет файлов репозитория: клонируем и перезапускаем.
bootstrap() {
    if ! command -v git >/dev/null 2>&1; then
        sudo apt update
        sudo apt install -y git
    fi
    if [[ -d $CLONE_DIR/.git ]]; then
        log "Обновляю $CLONE_DIR"
        git -C "$CLONE_DIR" pull --ff-only
    else
        log "Клонирую $REPO_URL в $CLONE_DIR"
        git clone "$REPO_URL" "$CLONE_DIR"
    fi
    exec bash "$CLONE_DIR/setup.sh" "$@" </dev/null
}

setup_kitty() {
    local src="$REPO_DIR/kitty" conf="$HOME/.config/kitty" f
    if ! command -v kitty >/dev/null 2>&1 || ! command -v gdbus >/dev/null 2>&1; then
        log "Устанавливаю kitty и gdbus"
        sudo apt update
        sudo apt install -y kitty libglib2.0-bin
    fi

    log "Копирую конфиги kitty в $conf"
    for f in kitty.conf intellij-dark.conf ru-layout.conf; do
        install_file "$src/$f" "$conf/$f"
    done

    log "Ставлю подсветку курсора по раскладке"
    install_file "$src/kitty-layout-cursor" "$HOME/.local/bin/kitty-layout-cursor" 755
    mkdir -p "$HOME/.config/autostart"
    cat >"$HOME/.config/autostart/kitty-layout-cursor.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Kitty layout cursor
Exec="$HOME/.local/bin/kitty-layout-cursor"
EOF

    if [[ -n ${DBUS_SESSION_BUS_ADDRESS:-} && -n ${XDG_RUNTIME_DIR:-} ]]; then
        setsid -f "$HOME/.local/bin/kitty-layout-cursor" >/dev/null 2>&1
    fi
    log "kitty настроен. Перезапустите все окна kitty, чтобы включилась подсветка курсора."
}

setup_helix() {
    local conf="$HOME/.config/helix" f
    # helix-setup.sh перезаписывает конфиги, поэтому сохраняем прежние.
    for f in config.toml languages.toml; do
        if [[ -f $conf/$f ]]; then
            cp -p "$conf/$f" "$conf/$f.bak-$STAMP"
            log "Прежний файл сохранён: $conf/$f.bak-$STAMP"
        fi
    done
    bash "$REPO_DIR/helix/helix-setup.sh" "$@"
}

setup_superfile() {
    local src="$REPO_DIR/superfile" conf="$HOME/.config/superfile" f
    if [[ ! -x $HOME/.local/bin/spf ]] && ! command -v spf >/dev/null 2>&1; then
        log "Скачиваю superfile $SPF_VERSION"
        local arch tmp bin
        arch=$(dpkg --print-architecture)
        tmp=$(mktemp -d)
        curl -fsSL "https://github.com/yorukot/superfile/releases/download/$SPF_VERSION/superfile-linux-$SPF_VERSION-$arch.tar.gz" \
            -o "$tmp/spf.tar.gz"
        tar xzf "$tmp/spf.tar.gz" -C "$tmp"
        bin=$(find "$tmp" -type f -name spf)
        install -D -m 755 "$bin" "$HOME/.local/bin/spf"
        rm -rf "$tmp"
    fi

    log "Копирую конфиги superfile в $conf"
    for f in config.toml hotkeys.toml theme/catppuccin-mocha-layout.toml; do
        install_file "$src/$f" "$conf/$f"
    done
}

main() {
    local source_file=${BASH_SOURCE[0]:-}
    REPO_DIR=""
    if [[ -f $source_file ]]; then
        REPO_DIR=$(cd "$(dirname "$source_file")" && pwd)
    fi
    if [[ ! -d $REPO_DIR/kitty || ! -d $REPO_DIR/helix || ! -d $REPO_DIR/superfile ]]; then
        bootstrap "$@"
    fi

    local section=all
    case ${1:-} in
        kitty | helix | superfile | all)
            section=$1
            shift
            ;;
        "" | --apt-rust) ;;
        *)
            echo "Использование: $0 [all|kitty|helix|superfile] [--apt-rust]" >&2
            exit 2
            ;;
    esac

    if [[ $section == all || $section == kitty ]]; then
        setup_kitty
    fi
    if [[ $section == all || $section == superfile ]]; then
        setup_superfile
    fi
    if [[ $section == all || $section == helix ]]; then
        setup_helix "$@"
    fi
}

# main в самом конце: при "curl | bash" оборванная загрузка ничего не выполнит.
main "$@"
