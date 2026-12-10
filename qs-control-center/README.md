# qs-control-center — быстрые настройки в духе Control Center

Расширение GNOME Shell 48: раскладка меню быстрых настроек (`Super+S` /
правый верхний угол) вместо ровной сетки 2×N — плитки-карточки, высокий
медиа-тайл, круглые кнопки без подписей. Часть проекта `x11-tools`.

## Зачем своё расширение

Стоковая сетка QS (`js/ui/quickSettings.js`, класс `QuickSettingsLayout`)
даёт только `column-span`: колонки равные, `row-span` нет, а медиаплеера в
меню GNOME 48 нет вовсе (`mpris.js` — только D-Bus-прокси для клавиш).
Поэтому «высокая» плитка, медиа-тайл и произвольная раскладка CSS-ом не
делаются — нужен свой layout manager и свой виджет.

Код GNOME Shell (GPL) не копируется: расширение живёт на публичном API
`St` / `Clutter` / `Gio` и переиспользует экспортируемые классы
`resource:///org/gnome/shell/ui/quickSettings.js`.

## Установка

```sh
make install-qs     # копирует каталог в ~/.local/share/gnome-shell/extensions
make check-qs       # проверки: файлы, enabled, shell-version, журнал
make uninstall-qs   # откат
```

Каталог расширения: `~/.local/share/gnome-shell/extensions/qs-control-center@hatebyfate`.

**Первая установка** (новый uuid) требует перезахода в сессию: GNOME 48
сканирует каталог расширений только при старте Shell, `Alt+F2 r` в 48 нет, а
`gnome-shell --replace` в systemd-сессии роняет юнит Shell — срабатывает
`org.gnome.Shell-disable-extensions.service`, который выключает **все**
пользовательские расширения (`disable-user-extensions=true`) и показывает
аварийный экран. Не пользоваться.

Дальше правки `app.js` / `layout.js` применяются без перезахода:

```sh
gnome-extensions disable qs-control-center@hatebyfate
gnome-extensions enable  qs-control-center@hatebyfate
```

`extension.js` — тонкий загрузчик: он импортирует `app.js?v=<время>`, потому
что GJS кэширует ESM-модули на процесс и обычный disable/enable запускал бы
старый код. Меняется только загрузчик (редко) — тогда нужен перезаход.

`stylesheet.css` перечитывается вместе с расширением; стили общей темы
(янтарь, стекло, кружки значков) приходят из `kitty-glass-shell` и здесь
не дублируются.

## Этапы

| Этап | Что | Состояние |
| --- | --- | --- |
| A | скелет: `metadata.json`, `extension.js`, `stylesheet.css`, цели `make install-qs/check-qs/uninstall-qs` | сделано |
| B | свой layout manager с `row-span` (`layout.js`), раскладка по видам плиток (`app.js`), загрузчик с cache-busting | сделано, ждёт визуальной проверки |
| C | медиа-тайл (MPRIS), «Не беспокоить», пилюля «Настройки» | — |

## Проверка вручную

```sh
gnome-extensions list --enabled | grep qs-control-center
journalctl --user -b -o cat | grep -i 'qs-control-center'
# меню: Super+S, снимок только поповера
import -window root /tmp/opencode/qs.png
```

## Файлы

- `metadata.json` — uuid `qs-control-center@hatebyfate`, `shell-version` 48.
- `extension.js` — точка входа; на этапе A только помечает сетку классом `cc-grid`.
- `stylesheet.css` — стили раскладки (не тема).
- `check.sh` — автотест, вызывается `make check-qs`.
