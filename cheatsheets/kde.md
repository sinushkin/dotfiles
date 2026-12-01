# Шпаргалка: раскладки KDE

| Клавиши | Действие |
|---|---|
| `ctrl+space`, `Menu` | переключить `us` / `ru` |

| Команда | Действие |
|---|---|
| `qdbus6 org.kde.keyboard /Layouts org.kde.KeyboardLayouts.getLayout` | номер текущей раскладки (0 — `us`) |
| `qdbus6 org.kde.keyboard /Layouts setLayout 0` | переключить на английскую |
| `cat ~/.config/kxkbrc` | настройки раскладок |
