# dotfiles

Мои настройки **kitty**, **Helix** и **superfile**. Садишься за новую машину, запускаешь один скрипт, получаешь привычное окружение.

## Быстрый старт

Нужны Debian 13 (trixie), `sudo` и `curl`.

```bash
curl -fsSL https://raw.githubusercontent.com/sinushkin/dotfiles/main/setup.sh | bash
```

Скрипт клонирует репозиторий в `~/dotfiles` и настраивает всё. Пароль `sudo` он может спросить по ходу работы.

Debian 12 или сервер, куда нужно только зайти и поправить код:

```bash
curl -fsSL https://raw.githubusercontent.com/sinushkin/dotfiles/main/setup.sh | bash -s -- helix --apt-rust
```

## По разделам

```bash
git clone https://github.com/sinushkin/dotfiles.git ~/dotfiles
cd ~/dotfiles
./setup.sh kitty              # только kitty
./setup.sh helix              # только Helix
./setup.sh superfile          # только superfile
./setup.sh helix --apt-rust   # Helix: cargo из apt, hx и rust-analyzer с GitHub
./setup.sh                    # всё
```

Повторный запуск безопасен: прежние конфиги сохраняются рядом как `*.bak-<дата-время>`.

## После установки

1. В KDE добавить раскладки `us` и `ru`: «Параметры системы → Клавиатура → Раскладки».
2. Закрыть все окна kitty и открыть заново.
3. Открыть новый терминал, чтобы подхватились `EDITOR=hx` и пути rustup.

## Разделы

| Раздел | Что внутри |
| --- | --- |
| [kitty](kitty/) | панели и горячие клавиши, тема IntelliJ Dark, сочетания в русской раскладке, цвет курсора по раскладке (в том числе в Helix и superfile) |
| [superfile](superfile/) | файловый менеджер: конфиг, горячие клавиши, тема Catppuccin Mocha |
| [helix](helix/) | Helix + Rust: конфиг, rust-analyzer, автоформатирование, грамматики, `hx` как редактор по умолчанию |

## Обновить репозиторий после изменения настроек

```bash
cd ~/dotfiles
cp ~/.config/kitty/*.conf kitty/
cp ~/.config/superfile/*.toml superfile/
cp ~/.config/superfile/theme/catppuccin-mocha-layout.toml superfile/theme/
git add -A && git commit -m "Update settings" && git push
```

Конфиг Helix правится в `helix/helix-config-template`: вместо команды переключения раскладки там стоит `@@LAYOUT_RESET_CMD@@`, скрипт подставляет её под конкретную машину.

## Референсы

- [Как сделать терминал в Linux красивым, быстрым и удобным](https://www.youtube.com/watch?v=UzWOX7-Tye8): гайд по кастомизации терминала (kitty, fish, superfile, Neovim)
