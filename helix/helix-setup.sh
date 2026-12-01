#!/usr/bin/env bash
# Настройка Helix (hx) + Rust на Debian 12/13:
# темы, tree-sitter грамматики (подсветка), rust-analyzer, автоформатирование.
#
# По умолчанию тулчейн ставится через rustup, а Helix собирается из
# исходников на коммите HELIX_REV (ветка master): в последнем релизе ещё нет
# автоподсветки символа под курсором. Грамматики скачиваются и собираются
# там же. Результат ставится в /opt/helix, прежняя версия — в /opt/helix.old.
# Другой коммит: HELIX_REV=<полный sha> ./helix-setup.sh
#
# На "тонких" машинах (например, удалённый сервер, куда нужно только
# зайти в Helix и посмотреть/поправить код) — флаг --apt-rust:
# cargo/rustc/rustfmt берутся из apt (есть в чистом bookworm), а hx и
# rust-analyzer, которых в Debian 12 нет вообще ни в main, ни в
# backports, скачиваются как готовые бинарники с GitHub releases.
# Официальный релиз hx уже содержит собранные грамматики — gcc не нужен.
# Релиз старше master, поэтому автоподсветка в этом режиме выключена.
#
# Использование:
#   ./helix-setup.sh                     # rustup + сборка Helix из исходников
#   ./helix-setup.sh --apt-rust          # apt cargo/rustc/rustfmt + hx/rust-analyzer с GitHub
#   ./helix-setup.sh --host acer         # скопировать скрипт+шаблон на acer по ssh и там же запустить
#   ./helix-setup.sh --host acer --apt-rust
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_NAME="$(basename "${BASH_SOURCE[0]}")"
CONFIG_TEMPLATE="$SCRIPT_DIR/helix-config-template"
# Проверенный коммит master (30.11.2026).
HELIX_REV="${HELIX_REV:-ffcec2edeb996a0169ca50e5d3e707cf1a1fb4b4}"
# Форматтер Markdown. JSON форматирует jq из apt.
RUMDL_VERSION="v0.3.10"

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

# hx в PATH — обёртка, указывающая на runtime из /opt/helix.
install_hx_wrapper() {
    sudo tee /usr/local/bin/hx > /dev/null <<'WRAP'
#!/bin/sh
export HELIX_RUNTIME=/opt/helix/runtime
exec /opt/helix/hx "$@"
WRAP
    sudo chmod +x /usr/local/bin/hx
}

build_helix() {
    local src="${XDG_CACHE_HOME:-$HOME/.cache}/helix-build"

    if [[ -x /opt/helix/hx ]] && /opt/helix/hx --version | grep -qF "(${HELIX_REV:0:8}"; then
        log "Helix ${HELIX_REV:0:8} уже установлен, сборка не нужна"
        return
    fi

    log "Скачиваю исходники Helix ${HELIX_REV:0:8} в $src"
    if [[ ! -d $src/.git ]]; then
        git init -q "$src"
        git -C "$src" remote add origin https://github.com/helix-editor/helix.git
    fi
    git -C "$src" fetch -q --depth 1 origin "$HELIX_REV"
    git -C "$src" checkout -q --detach FETCH_HEAD

    log "Собираю Helix (это несколько минут)"
    # Грамматики скачиваются отдельно ниже: при сборке сбой любой из них
    # прерывает всё. cargo запускается из каталога исходников, чтобы rustup
    # взял версию из rust-toolchain.toml.
    (cd "$src" && HELIX_DISABLE_AUTO_GRAMMAR_BUILD=1 cargo build --release --locked)

    log "Скачиваю и собираю tree-sitter грамматики (подсветка синтаксиса)"
    # fetch может частично падать на отдельных грамматиках (например,
    # gotmpl тянется по git-протоколу без токена) — это не критично,
    # поэтому не даём set -e оборвать скрипт до сборки остальных.
    # GIT_TERMINAL_PROMPT=0 — git не спрашивает логин GitHub, а просто падает.
    # CARGO_MANIFEST_DIR направляет грамматики в runtime исходников.
    CARGO_MANIFEST_DIR="$src/helix-term" GIT_TERMINAL_PROMPT=0 "$src/target/release/hx" --grammar fetch || true
    CARGO_MANIFEST_DIR="$src/helix-term" "$src/target/release/hx" --grammar build || true
    if [[ ! -f $src/runtime/grammars/rust.so ]]; then
        echo "Грамматика rust не собралась, Helix не установлен" >&2
        exit 1
    fi

    log "Устанавливаю Helix в /opt/helix"
    sudo rm -rf /opt/helix.new
    sudo install -D -m 755 "$src/target/release/hx" /opt/helix.new/hx
    tar -C "$src" --exclude=runtime/grammars/sources -cf - runtime \
        | sudo tar -C /opt/helix.new --no-same-owner -xf -
    sudo chmod -R a+rX /opt/helix.new
    if [[ -d /opt/helix ]]; then
        sudo rm -rf /opt/helix.old
        sudo mv /opt/helix /opt/helix.old
    fi
    sudo mv /opt/helix.new /opt/helix
    install_hx_wrapper
}

install_rumdl() {
    if command -v rumdl >/dev/null 2>&1 && [[ "$(rumdl --version)" == "rumdl ${RUMDL_VERSION#v}" ]]; then
        return
    fi
    log "Скачиваю rumdl $RUMDL_VERSION"
    local name url tmp
    name="rumdl-$RUMDL_VERSION-$(uname -m)-unknown-linux-musl.tar.gz"
    url="https://github.com/rvben/rumdl/releases/download/$RUMDL_VERSION/$name"
    tmp=$(mktemp -d)
    curl -fsSL "$url" -o "$tmp/$name"
    curl -fsSL "$url.sha256" -o "$tmp/$name.sha256"
    (cd "$tmp" && sha256sum -c --quiet "$name.sha256")
    tar xzf "$tmp/$name" -C "$tmp" rumdl
    sudo install -m 755 "$tmp/rumdl" /usr/local/bin/rumdl
    rm -rf "$tmp"
}

if [[ "$USE_APT_RUST" -eq 1 ]]; then
    log "Устанавливаю пакеты: cargo, rustc, rustfmt, git, curl, jq"
    sudo apt update
    sudo apt install -y cargo rustc rustfmt git curl jq

    log "Скачиваю Helix (prebuilt-релиз с готовыми грамматиками) с GitHub"
    HELIX_URL=$(gh_asset_url helix-editor/helix 'x86_64-linux\.tar\.xz')
    TMP_HX=$(mktemp -d)
    curl -fsSL "$HELIX_URL" -o "$TMP_HX/helix.tar.xz"
    tar xf "$TMP_HX/helix.tar.xz" -C "$TMP_HX"
    HELIX_SRC_DIR=$(find "$TMP_HX" -maxdepth 1 -mindepth 1 -type d -name 'helix-*')
    sudo rm -rf /opt/helix
    sudo mv "$HELIX_SRC_DIR" /opt/helix
    rm -rf "$TMP_HX"
    install_hx_wrapper

    log "Скачиваю rust-analyzer (prebuilt-бинарник) с GitHub"
    RA_URL=$(gh_asset_url rust-lang/rust-analyzer 'x86_64-unknown-linux-gnu\.gz')
    curl -fsSL "$RA_URL" | gunzip -c | sudo tee /usr/local/bin/rust-analyzer > /dev/null
    sudo chmod +x /usr/local/bin/rust-analyzer
else
    log "Устанавливаю пакеты: gcc, git, curl, jq"
    sudo apt update
    sudo apt install -y build-essential git curl jq

    # rustup мог быть установлен раньше, но ещё не попасть в PATH.
    PATH="$HOME/.cargo/bin:$PATH"
    if ! command -v rustup >/dev/null 2>&1; then
        log "Устанавливаю rustup + stable toolchain"
        curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --default-toolchain stable
        # shellcheck disable=SC1090
        source "$HOME/.cargo/env"
    fi

    log "Ставлю компоненты rust-analyzer и rustfmt"
    rustup component add rust-analyzer rustfmt

    build_helix
fi

install_rumdl

# Грамматики в ~/.config/helix/runtime (их собирала прежняя версия скрипта)
# имеют приоритет над /opt/helix/runtime и не подходят новой версии.
USER_GRAMMARS="$HOME/.config/helix/runtime/grammars"
if [[ -d $USER_GRAMMARS ]]; then
    OLD_GRAMMARS="$USER_GRAMMARS.bak-$(date +%Y%m%d-%H%M%S)"
    mv "$USER_GRAMMARS" "$OLD_GRAMMARS"
    log "Старые грамматики перенесены в $OLD_GRAMMARS"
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
if [[ "$USE_APT_RUST" -eq 1 ]]; then
    # Релизная версия не знает эту настройку и отвергла бы весь конфиг.
    sed -i '/^auto-document-highlight/d' "$HOME/.config/helix/config.toml"
fi

log "Пишу тему ~/.config/helix/themes/jetbrains_dark_layout.toml"
mkdir -p "$HOME/.config/helix/themes"
cat > "$HOME/.config/helix/themes/jetbrains_dark_layout.toml" <<'EOF'
# jetbrains_dark с курсором цвета №253 палитры терминала:
# в kitty скрипт kitty-layout-cursor делает его зелёным при раскладке ru.
inherits = "jetbrains_dark"

"ui.cursor.primary" = { fg = "#1e1f22", bg = "253" }
# Вхождения символа под курсором, как в IntelliJ. Без этой строки они красятся
# как выделение (светлым) и похожи на курсоры.
"ui.highlight" = { bg = "#373b39" }
EOF

log "Пишу ~/.config/helix/languages.toml (Rust, JSON, Markdown)"
cat > "$HOME/.config/helix/languages.toml" <<'EOF'
[[language]]
name = "rust"
language-servers = ["rust-analyzer"]
auto-format = true

[[language]]
name = "json"
auto-format = true
formatter = { command = "jq", args = ["."] }

[[language]]
name = "markdown"
# Без language server: иначе Helix запустит rumdl ещё и как LSP, а он
# помечает каждую длинную строку.
language-servers = []
auto-format = true
# MD001 выключен, чтобы форматирование не меняло уровни заголовков.
formatter = { command = "rumdl", args = ["fmt", "--silent", "--disable", "MD001", "-"] }
EOF

log "Готово. Проверка:"
/usr/local/bin/hx --version
/usr/local/bin/hx --health rust || true

log "Устанавливаю Helix как дефолтный редактор системы"
# update-alternatives для /usr/bin/editor (используется systemctl, git, etc)
sudo update-alternatives --install /usr/bin/editor editor /usr/local/bin/hx 100
# --set: прежняя запись на /usr/bin/hx имеет тот же приоритет.
sudo update-alternatives --set editor /usr/local/bin/hx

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
