#!/usr/bin/env bash
# Настройка новой машины (Debian 12/13): раскладки KDE, kitty, Helix, superfile и keyd.
#
#   curl -fsSL https://raw.githubusercontent.com/sinushkin/dotfiles/main/setup.sh | bash
#
#   ./setup.sh                      # всё
#   ./setup.sh kde                  # только раскладки KDE (Ctrl+Space)
#   ./setup.sh kitty                # только kitty
#   ./setup.sh helix                # только Helix
#   ./setup.sh superfile            # только superfile
#   ./setup.sh keyd                 # только keyd (правый Alt = Esc)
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

setup_kde() {
    if ! command -v kwriteconfig6 >/dev/null 2>&1; then
        log "KDE Plasma 6 не найдена, раскладки пропущены"
        return 0
    fi
    local conf=${XDG_CONFIG_HOME:-$HOME/.config}/kxkbrc old
    old=$(mktemp)
    if [[ -f $conf ]]; then
        cp -p "$conf" "$old"
    fi

    log "Настраиваю раскладки us, ru и переключение по Ctrl+Space и Menu"
    local pair
    for pair in LayoutList=us,ru VariantList=, DisplayNames=, \
        Options=grp:ctrl_space_toggle,grp:menu_toggle ResetOldOptions=true Use=true; do
        kwriteconfig6 --file kxkbrc --group Layout --key "${pair%%=*}" "${pair#*=}"
    done

    if [[ -s $old ]] && ! cmp -s "$old" "$conf"; then
        cp -p "$old" "$conf.bak-$STAMP"
        log "Прежний файл сохранён: $conf.bak-$STAMP"
    fi
    rm -f "$old"

    # KWin перечитывает раскладки по этому сигналу, перезаход не нужен.
    if [[ -n ${DBUS_SESSION_BUS_ADDRESS:-} ]]; then
        dbus-send --session --type=signal /Layouts org.kde.keyboard.reloadConfig
    fi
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
OnlyShowIn=KDE;
EOF

    # Скрипту нужна служба раскладок KDE: в других окружениях (LXQt) его не запускаем.
    if [[ -n ${XDG_RUNTIME_DIR:-} ]] && gdbus call --session --dest org.kde.keyboard \
        --object-path /Layouts --method org.kde.KeyboardLayouts.getLayout >/dev/null 2>&1; then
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

    if ! command -v batcat >/dev/null 2>&1; then
        log "Устанавливаю bat"
        sudo apt update
        sudo apt install -y bat
    fi
    if ! command -v glow >/dev/null 2>&1; then
        log "Устанавливаю glow"
        sudo apt update
        # В Debian 12 пакета нет: тогда .md в превью показывается как код.
        sudo apt install -y glow || log "glow не установлен"
    fi
    install_file "$src/bat" "$HOME/.local/bin/bat" 755

    log "Копирую конфиги superfile в $conf"
    for f in config.toml hotkeys.toml theme/catppuccin-mocha-layout.toml; do
        install_file "$src/$f" "$conf/$f"
    done
}

setup_keyd() {
    local src="$REPO_DIR/keyd/default.conf" dst=/etc/keyd/default.conf
    if ! command -v keyd.rvaiya >/dev/null 2>&1 && ! command -v keyd >/dev/null 2>&1; then
        log "Устанавливаю keyd"
        sudo apt update
        # В Debian 12 пакета нет: это не повод прерывать всю настройку.
        if ! sudo apt install -y keyd; then
            log "keyd не установлен, раздел пропущен"
            return 0
        fi
    fi

    if [[ -f $dst ]] && ! cmp -s "$dst" "$src"; then
        sudo cp -p "$dst" "$dst.bak-$STAMP"
        log "Прежний файл сохранён: $dst.bak-$STAMP"
    fi
    log "Копирую конфиг keyd в $dst и перезапускаю службу"
    sudo install -D -m 644 "$src" "$dst"
    sudo systemctl enable keyd
    sudo systemctl restart keyd
}

main() {
    local source_file=${BASH_SOURCE[0]:-}
    REPO_DIR=""
    if [[ -f $source_file ]]; then
        REPO_DIR=$(cd "$(dirname "$source_file")" && pwd)
    fi
    if [[ ! -d $REPO_DIR/kitty || ! -d $REPO_DIR/helix || ! -d $REPO_DIR/superfile || ! -d $REPO_DIR/keyd ]]; then
        bootstrap "$@"
    fi

    local section=all
    case ${1:-} in
        kde | kitty | helix | superfile | keyd | all)
            section=$1
            shift
            ;;
        "" | --apt-rust) ;;
        *)
            echo "Использование: $0 [all|kde|kitty|helix|superfile|keyd] [--apt-rust]" >&2
            exit 2
            ;;
    esac

    if [[ $section == all || $section == kde ]]; then
        setup_kde
    fi
    if [[ $section == all || $section == kitty ]]; then
        setup_kitty
    fi
    if [[ $section == all || $section == superfile ]]; then
        setup_superfile
    fi
    if [[ $section == all || $section == keyd ]]; then
        setup_keyd
    fi
    if [[ $section == all || $section == helix ]]; then
        setup_helix "$@"
    fi
}

# main в самом конце: при "curl | bash" оборванная загрузка ничего не выполнит.
main "$@"
