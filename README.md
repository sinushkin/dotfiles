# dotfiles

Установить весь стек одной командой (Debian 13, нужен `sudo`):

```bash
sudo apt update && sudo apt install -y curl && curl -fsSL https://raw.githubusercontent.com/sinushkin/dotfiles/main/setup.sh | bash
```

Мои настройки раскладок **KDE**, **kitty**, **Helix**, **superfile** и **keyd**. Садишься за новую машину, запускаешь одну команду, получаешь привычное окружение. Скрипт клонирует репозиторий в `~/dotfiles` и настраивает всё. Пароль `sudo` он может спросить по ходу работы.

## Только Helix на сервере

Debian 12 или сервер, куда нужно только зайти и поправить код (нужен `curl`):

```bash
curl -fsSL https://raw.githubusercontent.com/sinushkin/dotfiles/main/setup.sh | bash -s -- helix --apt-rust
```

## По разделам

```bash
git clone https://github.com/sinushkin/dotfiles.git ~/dotfiles
cd ~/dotfiles
./setup.sh kde                # только раскладки KDE
./setup.sh kitty              # только kitty
./setup.sh helix              # только Helix
./setup.sh superfile          # только superfile
./setup.sh keyd               # только keyd (правый Alt = Esc)
./setup.sh helix --apt-rust   # Helix: cargo из apt, hx и rust-analyzer с GitHub
./setup.sh                    # всё
```

Повторный запуск безопасен: прежние конфиги сохраняются рядом как `*.bak-<дата-время>`.

## Шпаргалки

- [Табы и панели](TABS.md): сводная таблица для kitty, superfile и helix
- [kitty](cheatsheets/kitty.md), [helix](cheatsheets/helix.md), [superfile](cheatsheets/superfile.md), [keyd](cheatsheets/keyd.md), [раскладки KDE](cheatsheets/kde.md)

## После установки

1. Закрыть все окна kitty и открыть заново.
2. Открыть новый терминал, чтобы подхватились `EDITOR=hx` и пути rustup.

## Разделы

| Раздел | Что внутри |
| --- | --- |
| [kde](kde/) | раскладки `us` и `ru`, переключение по `Ctrl+Space` и `Menu` |
| [kitty](kitty/) | панели и горячие клавиши, тема IntelliJ Dark, сочетания в русской раскладке, цвет курсора по раскладке (в том числе в Helix и superfile) |
| [superfile](superfile/) | файловый менеджер: конфиг, горячие клавиши, тема Catppuccin Mocha |
| [keyd](keyd/) | правый `Alt` работает как `Esc` |
| [helix](helix/) | Helix + Rust: конфиг, rust-analyzer, автоформатирование, грамматики, `hx` как редактор по умолчанию |

## Обновить репозиторий после изменения настроек

```bash
cd ~/dotfiles
cp ~/.config/kitty/*.conf kitty/
cp ~/.config/superfile/*.toml superfile/
cp ~/.config/superfile/theme/catppuccin-mocha-layout.toml superfile/theme/
cp ~/.local/bin/bat superfile/
cp /etc/keyd/default.conf keyd/
git add -A && git commit -m "Update settings" && git push
```

Конфиг Helix правится в `helix/helix-config-template`: вместо команды переключения раскладки там стоит `@@LAYOUT_RESET_CMD@@`, скрипт подставляет её под конкретную машину.

## Референсы

- [Как сделать терминал в Linux красивым, быстрым и удобным](https://www.youtube.com/watch?v=UzWOX7-Tye8): гайд по кастомизации терминала (kitty, fish, superfile, Neovim)
