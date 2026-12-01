# keyd

```bash
./setup.sh keyd
```

Переназначение клавиш на уровне системы через [keyd](https://github.com/rvaiya/keyd): работает в консоли, X11 и Wayland, во всех программах.

| Клавиша | Действие |
| --- | --- |
| правый `Alt` | `Esc` |

Скрипт ставит пакет `keyd`, копирует `default.conf` в `/etc/keyd/` (нужен `sudo`) и включает службу. В Debian 12 пакета нет: раздел пропускается.

- `[ids] *` — настройка действует на все клавиатуры.
- Правый `Alt` перестаёт работать как `Alt` / `AltGr`, остаётся левый.
- В Debian исполняемый файл называется `keyd.rvaiya`: `sudo keyd.rvaiya monitor` показывает коды нажатых клавиш.
- После правки `/etc/keyd/default.conf`: `sudo systemctl restart keyd`.
- Если клавиатура перестала слушаться, одновременное нажатие `Backspace` + `Escape` + `Enter` аварийно завершает keyd.
