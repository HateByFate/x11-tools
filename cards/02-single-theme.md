# 02. Одна тема для всех приложений

**Проблема.** Внешний вид уже почти единый, но собран из разных мест и в разных
палитрах: kitty — Vesper (`#101010`), GTK — Fluent-round-Dark с перекраской
(`#12151e`), Shell — своя тема, Telegram — своя палитра, Qt и Firefox не покрыты.
Нет одного источника цвета, поэтому любая правка делается в пяти файлах.

**Статус:** идея. **Риск:** низкий (конфиги, без пакетов). **Факты:** 2026-12-10.

## Факты (проверено)

- `gsettings`: `gtk-theme 'Fluent-round-Dark'`, `icon-theme 'Win11-Menus'`,
  `color-scheme 'prefer-dark'`, `font-name 'SF Pro Text 11'`,
  `cursor-theme 'WhiteSur-cursors'`, `cursor-size 24`.
- `~/.config/gtk-4.0/gtk.css` — 1010 строк: `@import "fluent-dark.css"`,
  перекраска Vesper, `@define-color accent_color #ffc799`, окно `#12151e`,
  view `#191e29`, карточки `#1b202b`. GTK3 — отдельный `~/.config/gtk-3.0/gtk.css`
  (3,4 КБ).
- kitty: фон `#101010`, курсор `#FFC799`, ANSI Vesper (`#99FFE4`, `#FFC799`).
- Shell: `~/.local/share/themes/kitty-glass-shell` (на базе Transparent shell theme
  4.8), панель `rgba(16,16,16,.72)`, hover янтарный; активна через
  `org.gnome.shell.extensions.user-theme name`.
- Иконки: `Win11-Menus → FluentFolders → Fluent-dark → Papirus-Dark`
  (`Fluent-icon-theme` в `~/.local/share/icons`), папки — из `FluentFolders`.
- Telegram Desktop: палитра `themes/telegram/Fluent-Vesper.tdesktop-palette`
  (в `~/debian-assistant`, генератор `gen_palette.py`).
- Qt: `QT_QPA_PLATFORMTHEME=qt5ct`, стоит только `qt5ct`; `qt6ct` и Kvantum нет.
  Telegram — Qt6, но рисует интерфейс сам, тема Qt на него не влияет (проверено
  ранее, см. `notes/telegram-theme-2026-12-10.md`).
- Flatpak: Valent, Vesktop, MissionCenter, Chromium, CrowTranslate, Tor Browser —
  доступ к теме нужно проверять через `flatpak override`.

## Что хотим

Один набор токенов (цвет, радиус, шрифт) → один вид в kitty, GTK3/GTK4,
libadwaita, Shell, иконках/папках, Telegram, Qt и Firefox. Смена палитры — в
одном файле, остальное генерируется.

## Варианты

**A. Токены + генераторы в `x11-tools`.** Каталог `theming/`: `palette.json`
(или `.css`) и скрипты, которые собирают `gtk-3.0/gtk.css`, `gtk-4.0/gtk.css`,
`kitty.conf`-include, CSS shell-темы, палитру `qt5ct/qt6ct` и Telegram. Применение
— `make install-theme`, перед записью бэкап. Минус: надо поддерживать генераторы.

**B. Точечно выровнять два цвета.** kitty `#101010` → `#12151e` (или GTK наоборот),
остальное не трогать. 5 минут, но Qt/Firefox и «один источник» не решаются.

**Решение:** A, этапами.

1. Зафиксировать базу: `#12151e` (GTK) против `#101010` (kitty) — решить, какой
   фон главный; акцент `#ffc799`, второй `#99ffe4`, текст `#e9e9ee`,
   радиус 12/16. Записать в токены.
2. Сгенерировать GTK3 + kitty + Shell; проверить Nautilus и GTK3-приложение
   (например, GIMP/Inkscape из плоского набора).
3. Qt6: поставить `qt6ct`, сгенерировать цветовую схему, переключить
   `QT_QPA_PLATFORMTHEME=qt6ct` (проверить, что Qt5-приложения не сломались).
4. Firefox: `userChrome.css`/`userContent.css` под тёмную палитру (опционально).
5. Flatpak: `flatpak override --user --filesystem=~/.themes:ro` и т.п., если тема
   не видна.

## Ограничения (из прошлых грабли)

- Не ставить `box-shadow: none` на `.nautilus-window` и не анимировать фон окна:
  дёрганье при открытии и ~3 % CPU в простое (см. `AGENTS.md`).
- Правки в `~/.config/gtk-4.0/gtk.css` применяются при старте приложения:
  после изменений `nautilus -q` и открыть окно заново.

## Проверка

Скриншот рядом: kitty, Nautilus, GTK3-приложение, Qt-приложение, Telegram,
Firefox. Плюс:

```sh
gsettings get org.gnome.desktop.interface gtk-theme
gsettings get org.gnome.shell.extensions.user-theme name
gsettings get org.gnome.desktop.interface icon-theme
```

## Откат

Бэкапы `gtk.css.bak-*` уже лежат рядом; генератор обязан писать
`*.bak-ГГГГММДД-ЧЧММ` перед заменой. Полный откат — `git checkout` плюс вернуть
`~/.config/gtk-4.0/gtk.css` из бэкапа, `nautilus -q`.

## Чеклист

- [ ] Решить базовый фон и зафиксировать токены (цвета, радиус, шрифт)
- [ ] Сгенерировать GTK3/GTK4 и сверить с текущим видом (не хуже)
- [ ] kitty: include из токенов вместо ручных цветов
- [ ] Shell: CSS темы из токенов (панель, меню, hover)
- [ ] Qt6: `qt6ct` + схема, проверить Qt5 и Telegram
- [ ] Firefox/Flatpak: решить, входит ли в объём
- [ ] `make install-theme` с бэкапами, проверка, откат
