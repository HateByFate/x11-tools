# theme — единый источник цветов (Vesper)

Одна палитра на всё окружение: **kitty, GTK4, GTK3, Qt5/Qt6, Firefox,
Telegram Desktop**.
Источник — `tokens.toml`, запись — `gen.py`. Вручную конфиги не правятся:
правка токена и повторный запуск генератора перезаписывают производные файлы.

```
tokens.toml   палитра: фон #101010, поверхности, текст, янтарь #ffc799, ANSI
gen.py        чтение токенов, перекраска и запись конфигов (Python 3.11+, stdlib)
settings.css  шаблон компонентного слоя «Настроек» (X-7, X-9 этап 1)
settings.py   подстановка [settings] и блок @theme:settings-* в gtk.css
tset.py       одно значение из GUI: стекло и прозрачности (ставится как theme-tset)
```

## Быстрая правка из «Настроек»

Группа «Тема» в «Внешнем виде» (патч `gnome-control-center-custom`) вызывает
`theme-tset` — ту же утилиту, что и вручную:

```sh
theme-tset get                 # glass=1, window=92, terminal=94, panel=72
theme-tset glass on|off        # стекло: alpha окон/терминала + blur в Blur my Shell
theme-tset set window 88       # прозрачность окон и шапки, процент
theme-tset set terminal 90     # kitty background_opacity
theme-tset set panel 72        # панель GNOME Shell (тема перечитывается сама)
```

Утилита правит `tokens.toml` (только `[alpha]`, заметки сохраняются) и сразу
запускает `gen.py --apply` + `settings.py --apply`. GTK4 не перечитывает
`gtk.css` на лету — окна примут новую прозрачность после перезапуска
приложения; тема Shell переключается туда-обратно сама; kitty — при
перезапуске (или `kitty @ set-background-opacity` при включённом remote control).
`make install` кладёт скрипт в `~/.local/bin/theme-tset` (имя `tset` занято
ncurses).

## Запуск

```sh
make theme-dry     # сухой прогон: что и на сколько изменится
make theme         # записать (бэкапы в ~/.cache/x11-theme-backups/)
make theme-check   # код 0/1: сходятся ли файлы с токенами
```

После записи: `nautilus -q`, новые окна kitty (`Ctrl+Shift+T`), перезапуск
Firefox и Qt-приложений. GNOME Shell перезапускать не нужно — достаточно
перечитать тему: `gsettings set org.gnome.shell.extensions.user-theme name ''`,
затем обратно `kitty-glass-shell`.

## Что генерируется

| Файл | Что внутри |
| --- | --- |
| `~/.config/kitty/theme.conf` | `background`, `color0..15`, вкладки, `background_opacity` из `[alpha].terminal`; `kitty.conf` получает `include theme.conf`, а старые цвета и `background_opacity` из него убираются |
| `~/.config/gtk-4.0/gtk.css` | блок `@define-color` + перекраска старой сине-серой рампы в комментариях/правилах + **генерируемый блок `@theme:begin … @theme:end`**: производные цвета (прозрачность, кромка), фон окна из `[alpha].window`, контурный свет `[rim]`, переходы из `[motion]` |
| `~/.config/gtk-4.0/fluent-dark.css` | рампа Fluent `#12151e…` → нейтральная `#101010…` (таблица `[gtk.legacy]`) |
| `~/.config/gtk-3.0/gtk.css` | те же замены (шапка `#17171B` → `#101010`) |
| `~/.config/qt5ct/colors/Vesper.conf` | схема из 22 ролей `QPalette`; в `qt5ct.conf` — `color_scheme_path` и `custom_palette=true` |
| `~/.config/qt6ct/colors/Vesper.conf` | то же для Qt6 (`qt6ct` в системе не стоит; файл на будущее) |
| `<профиль Firefox>/chrome/userContent.css` | `@import` нашей палитры: new tab, `about:home`, `about:preferences`, reader; правило для пустого `about:blank` |
| `<профиль Firefox>/chrome/vesper-palette.css` | переменные chrome (`--toolbar-*`, `--tab-*`, `--urlbar-*`) и переменные темы Monterey (`--gnome-toolbar-background`, `--gnome-tabstoolbar-background`, `--gnome-urlbar-*`, `--gnome-tabbar-tab-*`, `--theme-primary-*`) + цвет холста `about:blank` |
| `~/.cache/vesper-tdesktop-palette/Vesper.tdesktop-palette` | палитра Telegram Desktop: 577 ключей (правила `[telegram.rules]`), строки `ключ: #rrggbb;` — файл для ручного импорта в клиент |

GNOME Shell-тему (`~/.local/share/themes/kitty-glass-shell`) генератор **не
переписывает**, а дописывает в конец `gnome-shell.css` блок
`@theme:shell-begin … @theme:shell-end`: фон поповеров из `[alpha].menu`,
кромка из `[rim]`, быстрые настройки из `[alpha].qs_*` и `[metrics].qs_*`
(плитки, слайдеры, системные кнопки, фокус).
Остальную тему он только сверяет — панель с `rgba(bg, alpha.panel)` и акцент
с `[base].accent`; расхождение печатается предупреждением. После `make theme`
тему Shell нужно перечитать: переключить
`org.gnome.shell.extensions.user-theme name` на пустое и обратно.

## Слой «Настройки» (X-7, X-9 этап 1)

`settings.py` читает секцию `[settings]` (цвета ссылаются на `[base]`, чтобы
окно не выпадало из темы) и подставляет их в `settings.css`. Готовый блок
`@theme:settings-begin … @theme:settings-end` дописывается в конец
`~/.config/gtk-4.0/gtk.css`; `gen.py` его не трогает. В блоке — типографика
окна Настроек, карточки, состояния и переиспользуемые классы `cc-*`.
Область — `navigation-split-view` и `cc-*`, Nautilus не задевается.

Значения — дизайн-система мокапов
(`~/debian-assistant/docs/settings-mockups.md` → «Дизайн-система мокапов»):

- `[settings.colors]` — фон `#0f0f10`, карточка `#161616` (градиент
  `#1a1a1a→#161616`, кромка `rgba(255,255,255,.04)`), сильная карточка
  `#18181a` (`#1e1e20→#18181a`, кромка `.075`), текст `#ededf0`, muted
  `#85858c`, значение `#c2c2c8`, dim `#c0c0c6`, акцент `#ffc799`
  (`accent_soft` `.11`), success `#9ad6b0`, danger `#f08c8c`, а также
  градиенты/кромки свитча, слайдера, сегментов, кнопок, плитки, свотчей
  и сайдбара. Где значение есть в `[base]` — ссылка на токен
  (`accent`, `accent_fg`, `white`, `surface_alt`, `hover`, `border`…).
- `[settings.type]` — Cantarell / Noto Sans / DejaVu Sans; заголовок
  страницы 27/600, подзаголовок 12.8, подпись группы 12.8/600, строка
  13.8/500, подзаголовок строки 11.8, значение 12.6/500, значение
  слайдера 13/600, пилюля 11.5/600, кнопка 12.4/600.
  `settings.py` отображает `type` в плейсхолдеры `font_*`, веса `w_*` →
  `weight_*`.
- `[settings.metrics]` — строка 50 (46–62), отступы 18, кружок иконки 32
  (глиф 17, зазор 12), свитч 42×24 (бегунок 17.6), слайдер 5 (бегунок 16,
  ореол 3.5), сегменты 32/r10 (внутренний r7.5), кнопка 34, пилюля 25/r12.5,
  радио 17.2/8.8, шеврон 14, свотч 17/шаг 28/кольцо 25, плитка r12.
  Имена цветов и метрик не должны пересекаться — `settings.py` проверяет
  это при генерации.

### Классы компонентов `cc-*`

| Класс | Что это | Где используется |
| --- | --- | --- |
| `.cc-card`, `.cc-card-strong` | карточка обычная / сильная (градиент, r16, кромка) | `cc-overview*` (X-7), эталоны X-9 этапов 2–4 |
| `.cc-group`, `.cc-group-label`, `.cc-group-label-right` | группа: подпись 12.8/600 и карточка под ней; ссылка справа («Добавить…») | каркас и страницы этапов 3–4 |
| `.cc-row`, `.cc-row-compact`, `.cc-row-tall`, `.cc-row-separator` | строка h50 (46–62), отступы 18, разделитель `.04` | строки карточек (X-9) |
| `.cc-row-title`, `.cc-row-subtitle`, `.cc-row-value` | тексты строки 13.8/500, 11.8 muted, 12.6/500 | строки карточек |
| `.cc-icon-circle`, `.cc-icon-circle-accent`, `.cc-icon-glyph`, `.cc-icon-gap` | кружок 32 + глиф 17 (обычный и янтарный), зазор 12 | строки с иконкой, `cc-tile-icon` |
| `.cc-pill`, `.cc-pill-neutral`, `.cc-pill-accent`, `.cc-pill-success`, `.cc-pill-dot` | пилюля h25 r12.5: neutral/база, accent, success с точкой | шапки страниц X-7/X-8, `display_status_chip`, эталоны |
| `.cc-tile`, `.cc-tile-icon`, `.cc-tile-icon-accent`, `.cc-tile-title`, `.cc-tile-value` | плитка быстрого перехода (мягкий градиент, r12) | «Обзор» X-7, «Полезные настройки» X-9 |
| `.cc-page-title`, `.cc-page-subtitle` | заголовок 27/600 и подзаголовок 12.8 | шапка страниц X-7/X-8 и эталонов |
| `.cc-section-title` | алиас подписи группы 12.8/600 `#c0c0c6` | «Обзор» X-7 |
| `.cc-value`, `.cc-muted`, `.cc-accent` | значение 12.6/500, приглушённый, янтарный текст | «Обзор» X-7 |
| `.cc-segments`, `.cc-segment`, `.cc-segment-active` | сегменты: контейнер r10, выбранный `accent_soft` + янтарная кромка | «Масштаб», «Оформление» и др. |
| `.cc-switch`, `.cc-switch-knob`, `.cc-switch-on` (+ `switch.cc-switch > slider`) | свитч 42×24: ON-градиент/ореол, OFF-дорожка | строки с переключателем; работает на `GtkSwitch` и на своём боксе |
| `.cc-slider`, `.cc-slider-value` (+ `scale.cc-slider trough/highlight/slider/value`) | слайдер: трек 5px, заливка-градиент, бегунок 16px с ореолом, значение 13/600 | «Громкость», «Прозрачность», «Скорость» |
| `.cc-button`, `.cc-button-accent`, `.cc-button-secondary` | кнопка-пилюля h34: янтарь/`#1a1a1a` или secondary `.07` | «Проверить обновления», «Сменить пароль…» и др. |
| `.cc-radio`, `.cc-radio-on`, `.cc-radio-dot` | радио: кольцо 17.2 и точка 8.8 янтарь | «Питание», выбор режима |
| `.cc-chevron` | шеврон 14 `#85858c` | правый край строк с переходом |
| `.cc-swatch`, `.cc-swatch-selected`, `.cc-swatch-row` | свотч 17 (r8.5), выбранный с кольцом r12.5, шаг 28 | «Акцентный цвет» |
| `.cc-monitor-preview-*`, `.cc-monitor-bezel/screen/led` | превью монитора (X-7) | «Дисплеи» |
| `.cc-status-card`, `.cc-device-icon`, `.cc-status-name`, `.cc-status-meta` | карточка устройства на «Обзоре» (X-7) | «Обзор» |
| `.cc-metric`, `.cc-metric-value`, `.cc-metric-label` | метрика ресурсов (X-7) | «Обзор» |
| `.cc-category-card`, `.cc-category-title`, `.cc-category-row`, `.cc-more` | карточка категории (X-7) | «Обзор» |
| `.cc-title-pill`, `.cc-search-bar`, `.cc-sidebar-sep`, `.overview-header` | существующие селекторы патчей X-7/X-8 — сохранены | окно Настроек |
| `window.cc-window`, `.cc-sidebar`, `.cc-sidebar-nav`, `.cc-sidebar-search` | фон окна `#101010→#0f0f10` с тёплым пятном, шапка 56 px, монолитный сайдбар (поиск/навигация/профиль) | каркас X-9 этап 2 |
| `.cc-nav-indicator`, `.cc-profile`, `.cc-profile-avatar`, `.cc-profile-name`, `.cc-profile-account`, `.cc-profile-chevron` | янтарная полоса 3×15 активной строки (r10, подложка `.11`), закреплённый профиль внизу (аватар 34) | сайдбар X-9 этап 2 |
| `.section-heading label.heading` | заголовок категории: заглавные 10.4/600 `#73737b`, трекинг 0.9 | сайдбар X-9 этап 2 |

Патчи X-7/X-8 завязаны на старые имена (`cc-title-pill`, `cc-search-bar`,
`cc-overview*`, `cc-pill`, `cc-card`, `cc-tile`, группа «Тема») — они сохранены,
переоформлены только значения.

```sh
make theme          # gen.py + settings.py
make theme-check    # проверяет и блок Настроек
```

## Параметры вида: `[alpha]`, `[rim]`, `[motion]`, `[metrics]`

Вид задаётся числами в `tokens.toml`, а не правкой конфигов. Значения —
имена токенов, `#hex` или выражения: `rgba(bg, alpha.window)`,
`rgba(accent, 0.14)`, `gradient:card`. При alpha = 1.0 `rgba(...)` сводится
к `#hex`, поэтому плотный вид остаётся байт-в-байт прежним.

| Секция | Что задаёт | Куда попадает |
| --- | --- | --- |
| `[alpha]` | прозрачность поверхностей: `window`, `chrome`, `sidebar`, `card`, `menu`, `shell_menu`, `panel`, `terminal` | `@define-color theme_*` и палитра libadwaita в GTK4, меню Firefox (`menu`), поповеры Shell (`shell_menu`), `background_opacity` kitty, проверка панели Shell |
| `[rim]` | контурный свет: цвет, alpha, толщина | 1px-кромка `popover > contents` во всех GTK4-приложениях |
| `[motion]` | длительности `fast_ms`/`base_ms`/`slow_ms`, `ease`, `enabled` | секция 4 gtk.css целиком генерируется из этих чисел |
| `[metrics]` | радиусы окна/карточки/строки; плотность и размеры быстрых настроек Shell (`qs_*`) | `@theme:shell-*` в shell-теме: радиус/отступы/плитки/иконки/слайдер |

**Стекло.** `[alpha].window = 1.0` — плотное окно. 0.90–0.94 — стекло: под
окном должен быть blur (Blur my Shell → Applications уже включён), иначе
видны обои и чужие окна. Ниже 0.85 текст теряет контраст. Списки файлов,
поля ввода и текст остаются на плотной подложке.

**Поповеры.** Прозрачность у них разная поневоле: `[alpha].shell_menu = 0.88`
работает, потому что поповеры Shell размывает `blur-menus`; у GTK-поповеров и
меню Firefox blur под ними нет, поэтому `[alpha].menu = 1.0` — при 0.88 сквозь
меню был виден текст файлов.

**Контурный свет.** `[rim].alpha = 0` отключает кромку, `0.10–0.20` — «стекло».
Кромка ставится только поповерам: у окна Nautilus `box-shadow` трогать нельзя
(окно дёргается при открытии, см. `docs/HISTORY.md` → «Что уже закрыто»).

**Blur на X11.** mutter размытия не умеет, размывает расширение Blur my Shell.
Для окон обязателен `static-blur` — иначе blur-актёр остаётся за непрозрачной
поверхностью и текст под окном виден резко (проверено 2026-12-10), — и
приложение должно быть в `whitelist`:

```sh
D=~/.local/share/gnome-shell/extensions/blur-my-shell@aunetx/schemas
gsettings --schemadir $D set org.gnome.shell.extensions.blur-my-shell.applications static-blur true
gsettings --schemadir $D set org.gnome.shell.extensions.blur-my-shell.applications whitelist \
  "['org.gnome.Nautilus', 'TelegramDesktop', 'kitty']"
```

Панель Shell размывает отдельная секция `panel` (там `static-blur` уже `true`),
её `override-background` рисует `rgba(bg, alpha.panel)` из темы.

**Blur my Shell и QS.** По умолчанию расширение перекрашивает элементы быстрых
настроек своим CSS (`bms-popup-background-transparent .quick-toggle:checked
{ background-color: -st-accent-color !important }`), и янтарные плитки из
`[alpha].qs_*` не видны — они получают системный акцент (был жёлтый
`#c88800`). Нужен ключ, при котором blur остаётся, а стили элементов не
трогаются:

```sh
D=~/.local/share/gnome-shell/extensions/blur-my-shell@aunetx/schemas
gsettings --schemadir $D set org.gnome.shell.extensions.blur-my-shell.popup preserve-shell-theme true
```

**Анимации.** `[motion].enabled = false` гасит все переходы. Бесконечные
`@keyframes` запрещены — держат frame clock и дают ~3 % CPU в простое.
Анимация вкладок Nautilus (170 мс) живёт в `src/resources/style.css` патча,
её смена требует пересборки пакета.

## Telegram Desktop

Telegram Desktop (`/mnt/Disk/Telegram`) не читает ни GTK-тему, ни qt5ct: у него
своя палитра. `gen.py` собирает её из того же `tokens.toml` и пишет в

    ~/.cache/vesper-tdesktop-palette/Vesper.tdesktop-palette

Почему кэш: палитра — не конфиг приложения, а файл для ручного импорта в клиент.
В `~/.config` генератор ничего не кладёт, репозиторий тоже остаётся чистым;
файл восстановится любым `make theme`.

Как устроено:

| Что | Где |
| --- | --- |
| правила «ключ → цвет» | `[telegram.rules]` в `tokens.toml`: маски `fnmatch` (`dialogsBg*`), первое совпадение выигрывает, порядок строк важен |
| состав ключей (577) | `TDESKTOP_KEYS` в `gen.py`: 494 основного набора + 83 дополнительных, восстановлены из установленного клиента (`strings`) — в исходниках клиента шаблона нет |
| цвет | токен `[base]`/`[ansi]`, `#hex` или `mix(a, b, t)` (смешение, как в Qt-схеме) |

Формат — **не JSON**, а родной для клиента: строки `ключ: #rrggbb;`
(`Window::Theme::ReadPaletteValues` в `window/themes/window_theme.cpp`;
JSON-палитру клиент не разбирает). Альфа не нужна: палитра понимает
`#rrggbbaa`, но у Vesper прозрачных цветов нет.

```sh
make theme-dry      # в плане изменений будет и палитра Telegram
make theme          # записать (бэкап — ~/.cache/x11-theme-backups/)
make theme-check    # код 1, если файл разошёлся с правилами
```

### Как применить

1. `make theme` — файл появится в `~/.cache/vesper-tdesktop-palette/`.
2. Импорт в клиенте: Настройки → Настройки чатов → Темы → создать (или
   открыть) свою тему — откроется редактор темы. В редакторе есть пункт
   импорта темы: он открывает диалог с фильтром
   `Theme files (*.tdesktop-theme *.tdesktop-palette)`. Выбрать
   `Vesper.tdesktop-palette` — не-zip файл клиент читает как текстовую
   палитру и сразу применяет (`ImportFromFile` → `Window::Theme::Apply`
   в `window_theme_editor_box.cpp`). Отправка файла в «Избранное» штатным
   импортом не является.
3. Откат: в настройках выбрать встроенную тему («Ночная» / «Классическая»).
   Файл в кэше можно удалить — `make theme` его восстановит.

### После обновления клиента

Список ключей — снимок с установленной версии (`settingss` → 7.5.3). Новые
ключи клиент берёт из своих дефолтов: если после обновления где-то чёрный или
белый провал, ключ надо добавить в `TDESKTOP_KEYS` и правило в
`[telegram.rules]`. Обратное безопасно: неизвестные клиенту ключи он молча
игнорирует. Ключ из `TDESKTOP_KEYS` без правила — ошибка генератора: он
печатает имя ключа, а не пишет палитру с дырой.


## Что не покрыто

- **Геометрия Nautilus** (отступы, высоты строк, пилюли) вне блока `@theme:begin`
  остаётся ручной правкой `gtk.css`: генератор её не пересобирает. В блоке
  `@theme:begin` — только прозрачность, кромка и переходы.
- **GNOME Shell** — только блок `@theme:shell-begin` в конце
  `gnome-shell.css` (поповеры и плотность QS); остальная тема
  `kitty-glass-shell` правится руками. Панель и акцент только сверяются.
- **Подписи переключателей QS** — длинная («Режим питания» / «Производительный»)
  обрезалась при ширине 12em. Лечится шириной плитки `[metrics].qs_toggle_width`
  (сейчас 13.5em); если снова не влезает — расширить, QST не обязателен.

- **Telegram Desktop** — палитра генерируется (см. раздел выше), но
  встроенный в клиент редактор темы и «своя» тема из настроек остаются за
  пределами `tokens.toml`: цвета, которые клиент считает от акцента (облачные
  темы), генератор не пересчитывает.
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
4. Telegram — только внутри клиента: выбрать встроенную тему в настройках.
   На файлы в `~/.config` это не влияет; `~/.cache/vesper-tdesktop-palette/`
   можно удалить целиком.

`gsettings` генератор не трогает: тема GTK (`Fluent-round-Dark`), иконки и
курсор остаются как были.
