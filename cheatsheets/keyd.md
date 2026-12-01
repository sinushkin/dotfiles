# Шпаргалка: keyd

Правый `Alt` работает как `Esc`. Конфиг: `/etc/keyd/default.conf`.

| Команда | Действие |
|---|---|
| `sudo hx /etc/keyd/default.conf` | изменить конфиг |
| `sudo systemctl restart keyd` | применить изменения |
| `systemctl status keyd` | состояние службы |
| `sudo journalctl -u keyd -e` | журнал, ошибки в конфиге |
| `sudo keyd.rvaiya monitor` | коды нажатых клавиш (выход `ctrl+c`) |

Аварийно завершить keyd: одновременно `backspace` + `escape` + `enter`.
