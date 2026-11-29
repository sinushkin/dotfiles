# Helix + Rust

```bash
./setup.sh helix                          # Debian 13: rustup + hx из apt
./setup.sh helix --apt-rust               # Debian 12 / тонкая машина (только x86_64)
./helix/helix-setup.sh --host acer        # настроить удалённую машину по ssh
```

Скрипт ставит пакеты, пишет `~/.config/helix/config.toml` из `helix-config-template` и `languages.toml`, собирает грамматики, делает `hx` редактором по умолчанию (`EDITOR`, `update-alternatives`, `sudoers`).

Скрипт также пишет тему `jetbrains_dark_layout`: это `jetbrains_dark`, где основной курсор берёт цвет №253 палитры. В [kitty](../kitty/) он зелёный при раскладке `ru`.

## Клавиши

| Клавиши | Режим | Действие |
| --- | --- | --- |
| `Ctrl+S` / `Ctrl+Q` / `Ctrl+B` | normal | сохранить / выйти / `cargo build` |
| `Esc`, `Alt+;`, `Alt+ж` | insert | выйти в normal и переключить раскладку на английскую |
| `Alt+H/J/K/L` | insert | стрелки |
| `Alt+Y/U/I/O` | insert | Home / PageDown / PageUp / End |

Переключение раскладки определяется на месте: `qdbus6` в KDE (пакет `qdbus-qt6`) или `setxkbmap` в X11.
