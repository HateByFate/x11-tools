# theme — единый источник цветов (Vesper)

Одна палитра на всё окружение: **kitty, GTK4, GTK3, Qt5/Qt6, Firefox**.
Источник — `tokens.toml`, запись — `gen.py`. Вручную конфиги не правятся:
правка токена и повторный запуск генератора перезаписывают производные файлы.

```
tokens.toml   палитра: фон #101010, поверхности, текст, янтарь #ffc799, ANSI
gen.py        чтение токенов, перекраска и запись конфигов (Python 3.11+, stdlib)
```

## Запуск

```sh
make theme-dry     # сухой прогон: что и на сколько изменится
make theme         # записать (бэкапы в ~/.cache/x11-theme-backups/)
make theme-check   # код 0/1: сходятся ли файлы с токенами
```

После записи: `nautilus -q`, новые окна kitty (`Ctrl+Shift+T`), перезапуск
Firefox и Qt-приложений. GNOME Shell перезапускать не нужно — его тема не
меняется.

## Что генерируется

| Файл | Что внутри |
| --- | --- |
| `~/.config/kitty/theme.conf` | `background`, `color0..15`, вкладки; `kitty.conf` получает `include theme.conf`, а старые цвета из него убираются |
| `~/.config/gtk-4.0/gtk.css` | блок `@define-color` + перекраска старой сине-серой рампы в комментариях/правилах |
| `~/.config/gtk-4.0/fluent-dark.css` | рампа Fluent `#12151e…` → нейтральная `#101010…` (таблица `[gtk.legacy]`) |
| `~/.config/gtk-3.0/gtk.css` | те же замены (шапка `#17171B` → `#101010`) |
| `~/.config/qt5ct/colors/Vesper.conf` | схема из 22 ролей `QPalette`; в `qt5ct.conf` — `color_scheme_path` и `custom_palette=true` |
| `~/.config/qt6ct/colors/Vesper.conf` | то же для Qt6 (`qt6ct` в системе не стоит; файл на будущее) |
| `<профиль Firefox>/chrome/userContent.css` | `@import` нашей палитры: new tab, `about:home`, `about:preferences`, reader; правило для пустого `about:blank` |
| `<профиль Firefox>/chrome/vesper-palette.css` | переменные chrome (`--toolbar-*`, `--tab-*`, `--urlbar-*`) и переменные темы Monterey (`--gnome-toolbar-background`, `--gnome-tabstoolbar-background`, `--gnome-urlbar-*`, `--gnome-tabbar-tab-*`, `--theme-primary-*`) + цвет холста `about:blank` |

GNOME Shell-тему (`~/.local/share/themes/kitty-glass-shell`) генератор **не
пишет**: она уже в палитре `#101010` с янтарём. Он только проверяет панель
`rgba(16, 16, 16, 0.72)` и акцент `255, 199, 153`; расхождение печатается
предупреждением.

## Что не покрыто

- **Telegram Desktop** (`/mnt/Disk/Telegram`) рисует своей палитрой и не
  читает ни GTK, ни qt5ct. Для него нужен полный `.tdesktop-palette` (в бинаре
  шаблон не лежит текстом) и ручной выбор темы в настройках — отдельная
  задача X-2b.
- Преф `browser.display.background_color.dark` в Firefox ESR игнорируется
  (известный баг), поэтому холст `about:blank` красится правилом в
  `userContent.css`. Побочный эффект: так же красятся пустые `about:blank`
  iframe — на светлых сайтах такой прямоугольник может стать тёмным.
- **Иконки** (`Win11-Menus`) и **курсор** (`WhiteSur-cursors`) — вне палитры.
- Тема `fluent-dark.css` — копия из `~/.themes/Fluent-round-Dark`; если
  обновить тему пакетом, копию нужно обновить вручную и перезапустить
  генератор.

## Откат

1. `make theme-check` покажет, какие файлы разошлись.
2. Бэкапы каждого запуска — `~/.cache/x11-theme-backups/<дата-время>/`
   (плоские имена: путь с `/` заменён на `__`).
3. Полный откат: вернуть файлы из последнего бэкапа
   `cp ~/.cache/x11-theme-backups/…/__home__…__gtk.css` и т. п., затем
   `nautilus -q`. Kitty — `git`-версии нет, но `theme.conf` можно просто удалить
   и вернуть цвета из бэкапа `kitty.conf`.

`gsettings` генератор не трогает: тема GTK (`Fluent-round-Dark`), иконки и
курсор остаются как были.
