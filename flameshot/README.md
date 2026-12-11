# flameshot

Готовый `flameshot.ini` для GNOME — скриншотер без всего лишнего.

Это **не патч и не форк**: flameshot не трогается, меняется только пользовательский
конфиг. Файл кладётся в `~/.config/flameshot/flameshot.ini`, программа подхватывает
его при следующем запуске.

## Что убрано / изменено

| Настройка | Значение | Что это даёт |
| --- | --- | --- |
| `buttons` | `QList<int>{0, 2, 10}` | В панели только **карандаш**, **стрелка** и **копировать**. Нет «сохранить», «загрузить», «закрепить», текста, размытия и т.д. |
| `saveAfterCopy` | `false` | `Enter`/копирование кладёт снимок в буфер, на диск ничего не пишется. |
| `showHelp` | `false` | Нет окошка с подсказками по клавишам внизу экрана захвата. |
| `showDesktopNotification` | `false` | Flameshot не шлёт уведомлений. |
| `showStartupLaunchMessage` | `false` | Нет сообщения «запущен в фоне». |
| `uiColor` | `#808080` | Серая рамка выделения, маркеры и фон панели (было фиолетовое). |
| `contrastUiColor` | `#303030` | Цвет иконки активной кнопки. |
| `drawColor` | `#ff0000` | Карандаш, линия, стрелка, фигуры и текст по умолчанию **красные**. |
| `copyPathAfterSave` | `false` | Не копировать путь к файлу после сохранения (сохранения всё равно нет). |

## Установка

```sh
install -Dm644 flameshot/flameshot.ini ~/.config/flameshot/flameshot.ini
pkill -x flameshot || true   # следующий Print поднимет его заново
```

Если файл уже есть — сделайте бэкап: `cp ~/.config/flameshot/flameshot.ini{,.bak}`.

## Хоткей: `Print` → flameshot вместо штатного скриншота GNOME

Штатный скриншот GNOME Shell после каждого снимка кидает в уведомления миниатюру
с кнопкой «Показать в файлах»; отключить только это уведомление настройкой нельзя.
Поэтому `Print` переназначается на flameshot, а встроенные хоткеи Shell выключаются:

```sh
# выключить встроенный скриншот GNOME (Print, Shift+Print, Alt+Print)
gsettings set org.gnome.shell.keybindings show-screenshot-ui "[]"
gsettings set org.gnome.shell.keybindings screenshot "[]"
gsettings set org.gnome.shell.keybindings screenshot-window "[]"

# Print -> flameshot gui (кастомный хоткей custom1)
P=/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom1/
gsettings set org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:$P name 'Скриншот (flameshot)'
gsettings set org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:$P command 'flameshot gui'
gsettings set org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:$P binding 'Print'

# зарегистрировать custom1 (если есть другие кастомные хоткеи — добавьте их пути сюда же)
gsettings set org.gnome.settings-daemon.plugins.media-keys custom-keybindings "['/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom1/']"
```

Откат:

```sh
gsettings set org.gnome.shell.keybindings show-screenshot-ui "['Print']"
gsettings set org.gnome.shell.keybindings screenshot "['<Shift>Print']"
gsettings set org.gnome.shell.keybindings screenshot-window "['<Alt>Print']"
gsettings set org.gnome.settings-daemon.plugins.media-keys custom-keybindings "[]"
```

## Про строку `buttons`

Значение — внутренняя сериализация Qt (`@Variant(...)`), это `QList<int>` с номерами
инструментов: `0` — карандаш, `2` — стрелка, `10` — копировать (нумерация из
`CaptureTool::Type` в исходниках flameshot). Вручную эту строку лучше не править:
при ошибке flameshot молча откатится на полный набор кнопок.

Если после обновления flameshot панель снова станет полной или появится диалог
ошибки конфигурации — удалите строку и настройте кнопки в `flameshot config`:

```sh
sed -i '/^buttons=/d' ~/.config/flameshot/flameshot.ini
```

## Проверено на

- Debian 13, GNOME Shell 48.7, сессия X11;
- flameshot 12.1.0 (Debian).

**С 2026-12-11 сессия — Wayland.** Конфиг остаётся тем же, но на Wayland flameshot
снимает через портал XDG и может спрашивать разрешение на захват экрана; прежние
проверки (панель кнопок, копирование в буфер) выполнены на X11. Скриншоты по
умолчанию — родной GNOME (Print), flameshot — для разметки.

Конфиг переживает обновления пакета: `~/.config` не перезаписывается.
При мажорном апгрейде flameshot (например, переход на Qt6) формат `buttons`
может измениться — данные не потеряются, просто вернётся набор по умолчанию.
