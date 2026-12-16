# gnome-tools — контекст для агента

Проект: **gnome-tools** (каталог `~/x11-tools`, git, лицензия MIT; переименован из
`x11-tools` 2026-12-11, каталог и GitHub оставлены прежними). Debian 13,
GNOME 48.7 / mutter 48.7. С 2026-12-11 сессия — **Wayland** (NVIDIA 550,
`nvidia-drm.modeset=1` + `NVreg_PreserveVideoMemoryAllocations=1`); X11 —
`~/debian-assistant/scripts/gdm-session.sh x11`.

**Здесь только актуальное:** инварианты, текущее состояние, команды, карта файлов.
История и журнал решений (аудит Wayland, X-3, X-6, X-7, X-8) — `docs/HISTORY.md`.
Планы и невыполненное (Nautilus, X-1…X-4, roadmap) — `docs/PLAN.md`.
Читай их только если задача касается этих разделов, а не «на всякий случай».
Пользовательская документация — `README.md` и `README.md` каталогов.

## Статус в Wayland

Сессия — **Wayland** (GNOME 48.7, NVIDIA 550). X11 доступен:
`~/debian-assistant/scripts/gdm-session.sh x11` (обратно — `wayland`).

| Утилита | Wayland | Комментарий |
| --- | --- | --- |
| `midmove` | **патч mutter** | XTest/Xlib-бинарник — только X11; для Wayland `mutter-custom/` собирает mutter с веткой в `meta_window_handle_ungrabbed_event()` (голая средняя над kitty → `begin_grab_op(MOVING)`). Расширение Shell `midmove/wayland/midmove@hatebyfate` **не работает** — см. ниже; оно осталось как история подхода |
| `nautilus-refresh` | **работает** | с 2026-12-09 пункт меню вызывает GAction `slot.reload` прямо в процессе Nautilus; XTest-бинарник остался запасным путём для старых версий |
| `headbat` | работает | HID + appindicator, от типа сессии не зависит |
| `micmon` | работает | PulseAudio/PipeWire |
| `evshot` | сам выходит | на Wayland Print обрабатывает Shell; проверено 2026-12-11: при открытом меню тоже работает. evshot нужен только на X11 |
| `flameshot` | через портал | просит разрешение на захват; единственный путь к стрелкам/тексту |

**Скриншоты:** Print → родной GNOME (область/экран/окно, файл в `~/Pictures/Снимки экрана`
+ буфер). Задержки и разметки у него нет.

### midmove на Wayland (патч mutter)

Расширение Shell `midmove/wayland/midmove@hatebyfate` **не работает**, и это
проверено на 48.7: mutter обрабатывает события как фильтр Clutter
(`clutter_event_add_filter`) раньше актёров сцены, а для событий над
Wayland-клиентом `meta_wayland_compositor_handle_event()` отдаёт нажатие
клиенту и возвращает `TRUE` → фильтр отдаёт `STOP`, и до `global.stage`
с её сигналом `captured-event` событие не доезжает. Виртуальное устройство
обманывает отладку: синтетические события до сцены доходят, потому что
клиенту отдаются только события **физических** устройств.

Работает патч в самой mutter — `mutter-custom/` (см. раздел ниже).
Средняя кнопка над kitty сразу начинает `META_GRAB_OP_MOVING`, дальше окно
двигает штатный `src/compositor/meta-window-drag.c` (прилипание к краям,
тайлинг). Короткий клик вставкой не работает: отдать нажатие+отпускание
клиенту на Wayland нечем — осознанная плата за перемещение.

**Грабли (2026-12-11):** отпускание средней **не** завершало drag, окно
висело на курсоре до следующего клика. Причина: drag завершается по
`button == meta_prefs_get_mouse_button_resize()`, а при
`org.gnome.desktop.wm.preferences resize-with-right-button = true` (стоял у нас)
это **3**, не 2. Лечится `button == 2` в условии (`02-middle-release-ends-drag.patch`,
mutter `+our2`); ключ можно держать любым.

## Состояние на 2026-12-11

- Этап 0: раздел, внешняя карточка и задачи написаны (коммит `ce024e0`).
- Этап 1: `+our5`, `[settings]` + `theme/settings.{css,py}` +
  `06-header-help.patch`; «⋯» → «?», типографика и карточки окна.
- Этап 2: `+our6`, `CcOverview`, строка «Обзор», `07-overview` +
  `07-po-ru-overview`; 12/12, снимки `stage2-overview` и `stage2-collapsed`.
- Этап 3, шаг A: `+our7`, `08-display.patch` — заголовок/подзаголовок/пилюля
  состояния в контенте «Дисплея», шапка без дубля, группа «Монитор»; 13/13,
  снимки `stage3-display` и `stage3-narrow`.
- Этап 3, шаг B, часть 1: `+our13`, `09-display-preview.patch` — превью
  монитора в карточке «Монитор» (безeль, экран 21:9, LED, подпись); 14/14,
  снимки `stage3b-preview` и `stage3b-narrow`.
- Этап 3, шаг B, части 2–3: `+our14`, `10-display-scale.patch` и
  `11-night-light-dialog.patch` — «Масштаб» отдельной карточкой, ночной свет
  диалогом; 16/16, снимки `stage3b2-*` и `stage3b3-*`.
- Исправление «Обзора»: `+our15`, `12-overview-lifecycle.patch` — страница
  держится ссылкой окна (причина CRITICAL и SIGSEGV — плавающая ссылка из
  `adw_navigation_page_new`); 17/17, ресайз под Xvfb чист.
- Этап 4: `+our16`, `13-search-index.patch` + `13-po-ru-search-index.patch` —
  поиск по конкретным строкам настроек (26 записей, заголовок «Настройки»,
  переход в панель); 19/19, снимки `search-*` и `after-click-power`.
- X-7 закрыт: этапы 0–4 сделаны. X-3 («Питание» как на десктопе) — сделано
  2026-12-11, `+our17`: батарейные строки стоковый код скрывает сам,
  `14-power-desktop.patch` убирает автосон; профиль PPD `balanced`,
  `power-saver-profile-on-low-battery false`.
- X-8 (тема в «Настройках») — сделано 2026-12-11, `+our18`: `theme/tset.py`
  (`theme-tset`) + группа «Тема» в «Внешнем виде» (свитч стекла, ползунки
  окон/терминала/панели); 21/21, снимок `2026-12-11-x8-theme.png`.


## Два разных типа артефактов

1. **Свои C-бинарники:** `midmove/`, `headbat/`, `nautilus-refresh/`, `micmon/` —
   собираются `make`, ставятся в `~/.local/bin`. Ничего не патчат.
2. **Патчи чужих пакетов:** всё, что с `nautilus-` в названии, плюс
   `gnome-control-center-custom/` и `mutter-custom/`. Это не утилиты, а
   **патч-пакетная сборка дистрибутива**: `apt source` → патчи → `.deb` →
   `dpkg -i`. Требует `sudo` на сборку (`apt-get build-dep`) и установку.

Плюс конфиги без кода: `flameshot/`, `nautilus-templates/`, `nautilus-scripts/`,
`theme/`, `qs-control-center/`.

## mutter-custom — midmove для Wayland

`mutter-custom/rebuild.sh` берёт `apt source mutter`, накладывает два патча и
собирает `.deb`:

| Патч | Что делает |
| --- | --- |
| `01-kitty-middle-drag.patch` | ветка в `meta_window_handle_ungrabbed_event()` (`src/core/window.c`): голая средняя кнопка над kitty → `meta_window_begin_grab_op(MOVING)`. До клиента событие уже не доходит, поэтому перехват живёт здесь |
| `02-middle-release-ends-drag.patch` | `button == 2` в условии завершения drag (`src/compositor/meta-window-drag.c`), иначе при `resize-with-right-button = true` отпускание средней игнорируется |

```sh
make mutter-custom            # ~15 мин, .deb в ~/.cache/mutter-custom
make install-mutter-custom    # dpkg -i четвёрки + hold (через sudo)
make check-mutter             # 10 проверок
```

Стоит `48.7-0+deb13u1+our2`; на hold — `libmutter-16-0`, `mutter-common`,
`mutter-common-bin`, `gir1.2-mutter-16` (у gir жёсткое `= версия`: поставить
часть пакетов = получить снос `gnome-shell` через `apt-get -f install`, так и
случилось 2026-12-11). Откат: `make unhold-mutter` +
`sudo apt install --reinstall libmutter-16-0 mutter-common mutter-common-bin gir1.2-mutter-16`.
Изменения видны только после перезахода в сессию — compositor уже в памяти.

## nautilus-custom — главное

`nautilus-custom/rebuild.sh` собирает **одну** сборку Nautilus со всеми правками
(раньше было несколько сборок, они затирали друг друга: у всех один
`/usr/bin/nautilus` и один `nautilus.mo`).

| Патч | Что делает | Файлы |
| --- | --- | --- |
| `../nautilus-places-hide/01-places-hide.patch` (624 строки) | скрываемые места в сайдбаре, подменю с галочками, ключ `hidden-places` в gsettings, перевод двух новых пунктов | `data/org.gnome.nautilus.gschema.xml`, `src/gtk/nautilusgtkplacessidebar.c`, `po/ru.po` |
| `../nautilus-menu-icons/*.patch` (4 шт.) | иконки в контекстном меню и меню пути; заодно убраны «Отправить по эл. почте…» и «Видимые столбцы…» | `meson.build`, `src/resources/ui/nautilus-files-view.ui`, `src/nautilus-pathbar.c` |
| `../nautilus-menu-icons/nautilus-menu-icons.c/.h` | реализация вставки иконок | копируются в `src/` |
| `05-po-ru-labels.patch` (11 строк) | «Отправить в корзину» → «Удалить» | `po/ru.po` |
| `../nautilus-toolbar-layout/01-toolbar-left.patch` (125 строк) | раскладка шапки: путь и история слева, поиск справа; `show-title=false`, иначе AdwHeaderBar рисует заголовок окна | `src/resources/ui/nautilus-toolbar.ui` |
| `../nautilus-toolbar-layout/02-single-topbar.patch` | одна шапка на всё окно: `NautilusToolbar` поднят над `AdwOverlaySplitView`, у сайдбара убрана своя `AdwHeaderBar`, «⋯» добавлена в общую шапку | `src/resources/ui/nautilus-window.ui`, `nautilus-toolbar.ui` |
| `../nautilus-toolbar-layout/03-app-menu.patch` | модель `app_menu` передаётся кнопке «⋯» из окна — Undo/Redo сохраняют динамические подписи | `src/nautilus-window.c`, `src/nautilus-toolbar.c/.h` |
| `../nautilus-toolbar-layout/04-header-tweaks.patch` | «⋯» → шестерёнка, кнопка режима без «▾» и без меню «Параметры отображения» | `nautilus-toolbar.ui`, `nautilus-view-controls.ui/.c` |
| `../nautilus-toolbar-layout/05-search-pill.patch` | поиск-лупа разворачивается в пилюлю справа, путь по ширине содержимого | `nautilus-toolbar.ui/.c`, `nautilus-window-slot.*`, `nautilus-pathbar.c` |
| `../nautilus-toolbar-layout/06-search-icon.patch` | значок поиска — `system-search-symbolic` вместо «папки с лупой» | `nautilus-toolbar.ui`, `nautilus-query-editor.c` |
| `../nautilus-toolbar-layout/07-settings-button.patch` | шестерёнка не открывает поповер: `GtkButton` с `app.preferences`, класс `settings-button` | `nautilus-toolbar.ui/.c` |
| `../nautilus-toolbar-layout/08-tab-switch-animation.patch` | переключение вкладок: новая страница въезжает справа — `opacity` 0.55→1 и сдвиг 14 px за 170 мс. Классы `tab-switch-a/b` ставит C, анимация (`transform` + `opacity`) — в `style.css` приложения: в API виджета GTK 4 трансформы нет, CSS `transform` в 4.18 анимируется | `src/nautilus-window.c`, `src/resources/style.css` |
| `../nautilus-settings-window/01-preferences-window.patch` | окно настроек вместо `AdwPreferencesDialog`: сайдбар-карточка, 8 разделов, компактный размер | `src/resources/ui/nautilus-preferences-dialog.ui`, `src/nautilus-preferences-dialog.c` |
| `../nautilus-settings-window/02-po-ru-settings.patch` | перевод новых строк окна (Поведение, Действия, Дата и время, …) | `po/ru.po` |
| `../nautilus-settings-window/03-stack-transition.patch` | разделы окна меняются плавно: `crossfade` 180 мс вместо мгновенной подмены страницы | `src/resources/ui/nautilus-preferences-dialog.ui` |
| `../nautilus-settings-window/04-stack-non-homogeneous.patch` | `GtkStack` не однороден по высоте: прокрутка идёт по содержимому видимого раздела, а не по самому высокому | `src/resources/ui/nautilus-preferences-dialog.ui` |
| `../nautilus-settings-window/05-preferences-lifecycle.patch` (33 строки) | закрытие окна настроек прячет его (`hide-on-close`), а не уничтожает; иначе `gtk_window_present()` по кэшу показывает пустой белый «зомби», который не реагирует ни на мышь, ни на закрытие. Плюс проверка `gtk_window_get_child()` перед `present` — кэш сбрасывается, если окно всё-таки уничтожили | `nautilus-preferences-dialog.ui/.c` |
| `../nautilus-list-columns/01-list-columns.patch` | «Столбцы списка» в окне настроек: переключатели видимости столбцов (пишут `default-visible-columns`) и ключ `show-star-column` для «звезды» | `data/org.gnome.nautilus.gschema.xml`, `src/nautilus-global-preferences.h`, `src/nautilus-list-view.c`, `nautilus-preferences-dialog.ui/.c` |
| `../nautilus-list-columns/02-po-ru-columns.patch` | перевод группы «Столбцы списка» | `po/ru.po` |
| `../nautilus-toolbar-layout/04-header-tweaks.patch` | «⋯» → шестерёнка; кнопка режима без «▾» (`AdwSplitButton` → `GtkButton.view-toggle`), меню «Параметры отображения» вырезано | `src/resources/ui/nautilus-toolbar.ui`, `nautilus-view-controls.ui`, `src/nautilus-view-controls.c` |
| `../nautilus-toolbar-layout/05-search-pill.patch` | поиск — круглая лупа → разворачивается в пилюлю с полем ввода справа; клик мимо поля закрывает поиск; путь по ширине содержимого до 520 px | `nautilus-toolbar.ui/.c`, `nautilus-window-slot.c/.h`, `src/nautilus-pathbar.c` |
| `../nautilus-toolbar-layout/06-search-icon.patch` | значок поиска — обычная лупа `system-search-symbolic` (кнопка и префикс поля) | `nautilus-toolbar.ui`, `src/nautilus-query-editor.c` |
| `../nautilus-toolbar-layout/09-search-blank-click.patch` (132 строки) | клик по пустому месту шапки закрывает поиск: нажатие вне пилюли запоминается, отпускание (не перетаскивание окна) закрывает поиск; кнопки шапки по-прежнему закрывают его focus-leave | `src/nautilus-toolbar.c` |
| `../nautilus-toolbar-layout/10-sidebar-blank-click.patch` (54 строки) | клик по пустому месту сайдбара закрывает поиск активного слота: `GtkGestureClick` на `places_sidebar`; строки и так закрывали его фокусом | `src/nautilus-window.c` |

Порядок и идемпотентность заданы в `rebuild.sh`: он проверяет `place_is_hidden` в
`nautilusgtkplacessidebar.c`, наличие `src/nautilus-menu-icons.c` и строку `_Удалить`
в `po/ru.po`; применённый наполовину исходник считает ошибкой и просит другой `WORKDIR`.

```sh
./nautilus-custom/rebuild.sh           # .deb в $WORK (=/tmp/opencode/nautilus-custom)
./nautilus-custom/rebuild.sh install   # + dpkg -i nautilus_*.deb nautilus-data_*.deb + nautilus -q
make nautilus-custom / make install-nautilus-custom
```

Иконочная тема меню (`Win11-Menus`, Fluent System Icons, MIT) ставится отдельно:
`make install-icons-theme` → `~/.local/share/icons/Win11-Menus`, переключает
`gsettings set org.gnome.desktop.interface icon-theme 'Win11-Menus'`
(откат: `icon-theme FluentFolders`, затем `nautilus -q`).

### Проверить, что стоит именно наша сборка

```sh
make check-nautilus        # 12 проверок, код 1 при провале
```

Вручную то же самое:

```sh
strings /usr/bin/nautilus | grep -cE 'show-place-|Show in Sidebar'   # >0 — наш
strings /usr/bin/nautilus | grep -q 'nautilus_menu_icons_install'    # иконки меню
strings /usr/bin/nautilus | grep -c 'view.send-email'                # 0 — пункт убран
strings /usr/bin/nautilus | grep -q 'settings-action'                # окно настроек
strings /usr/bin/nautilus | grep -q 'preferences-system-symbolic'    # шестерёнка-кнопка
strings /usr/bin/nautilus | grep -q 'column_star_row'                # столбцы списка
msgunfmt /usr/share/locale/ru/LC_MESSAGES/nautilus.mo | grep -A1 '^msgid "Mo_ve to Trash"'   # msgstr "_Удалить"
gsettings get org.gnome.nautilus.preferences hidden-places           # массив URI
gsettings get org.gnome.nautilus.list-view show-star-column          # ключ «звезды»
```

Откат к стоковому пакету: `make unhold-nautilus && sudo apt install --reinstall nautilus`
(без снятия hold apt не станет менять зафиксированный пакет). Ключ `hidden-places`
остаётся в dconf, стоковому Nautilus он не мешает.

## Задачи и карточки

**Задачи живут в Taskwarrior и Vikunja, а не в файлах проекта.** Новая идея сразу
становится задачей; `.md`-карточек в репозитории нет и заводить их не надо
(каталог `cards/` удалён 2026-12-10).

```sh
task project:gnome-tools list    # задачи проекта
projects add gnome-tools "…"     # добавить задачу (Taskwarrior)
projects sync                    # Taskwarrior → Vikunja (или ждать таймер, 30 мин)
projects edit gnome-tools        # карточка проекта в ~/debian-assistant
```

- Проект в Taskwarrior/Vikunja — `gnome-tools` (переименован из `x11-tools`
  2026-12-11, задачи перенесены), синхронизация двусторонняя
  (`vikunja-sync.timer`).
- Приоритет: `H` — мешает работе или сильно заметно, `M` — улучшение,
  `L` — вкусовое.
- Заголовок — короткая суть; аннотация — дата, раздел плана и ключевой факт.
  Пример: `task 31 annotate "2026-12-10 AGENTS.md § GNOME-окружение: libpulse уже слинкован"`.
- Сделал → `task <id> done`, Vikunja обновится синком. План/карточку вручную не
  правим.
- **План** — `docs/PLAN.md` (Nautilus, X-1…X-4, roadmap); история решений —
  `docs/HISTORY.md`. **Единственная карточка проекта** — внешняя,
  `~/debian-assistant/projects/cards/gnome-tools.md` (`projects edit gnome-tools`),
  в git она не входит.

## Где что искать

- Задачи проекта — `task project:gnome-tools list` (Vikunja: `projects sync`);
  файлов-карточек в репозитории нет, план — `docs/PLAN.md`.
- QS-редизайн (X-4c): целевой вид — мокапы `~/debian-assistant/mockups/qs-glass/`
  (`qs-glass-dark.png`, `qs-glass-light.png`, scene-версии; генератор `make_qs.py`);
  отличия от текущего кода — `qs-control-center/README.md` → «Дизайн-референс:
  мокапы qs-glass v3».
- Мокапы «Настроек» GNOME (не QS, согласование до переноса в патчи):
  `~/debian-assistant/mockups/settings/` — 25 страниц (`png/`, `svg/`,
  `settings-index.png`, генератор `make_settings.py`); полное состояние и
  дизайн-система — `~/debian-assistant/docs/settings-mockups.md`.
- Тема окружения — `theme/tokens.toml` + `theme/gen.py` (`make theme`,
  `make theme-check`); конфиги kitty/GTK/Qt/Firefox только генерируются.
  В `~/.config/gtk-4.0/gtk.css` секция 4 (переходы) и блок
  `@theme:begin … @theme:end` — сгенерированы; руками правится только
  геометрия вне блока (секция 6 — «Настройки» GNOME, X-6 — ручная).
  В shell-теме генерируется только хвостовой блок
  `@theme:shell-begin … @theme:shell-end` (поповеры + плотность QS).
- Рабочий исходник после сборки: `~/.cache/nautilus-custom/nautilus-<версия>`
  (другой каталог — `WORKDIR=… ./nautilus-custom/rebuild.sh`).
- Исходник Настроек: `~/.cache/gnome-control-center-custom/gnome-control-center-<версия>`
  (патчи — `gnome-control-center-custom/*.patch`, сборка — `make control-center`).
  Панель звука в 48.4: `panels/sound/cc-sound-panel.{ui,c}`; своих ключей
  gsettings патч не добавляет.
- `micmon`: исходник `micmon/micmon.c`, маркер `mic-monitor`, проверка —
  `micmon status; echo $?` и `pactl list short modules | grep loopback`.
- X-6 («Настройки» GNOME как окно настроек Nautilus): эталон —
  `nautilus-settings-window/{01-preferences-window.patch,settings.css,README.md}`;
  цель — `~/.cache/gnome-control-center-custom/gnome-control-center-48.4/shell/`
  (`cc-window.ui/.c`, `cc-panel-list.ui/.c`, `cc-panel.ui`); план и значения —
  `docs/HISTORY.md` → «X-6». Проверка — снимок окна `import -window <id>` и гистограмма:
  синих `#3281ea/#1a73e8` быть не должно, янтарь `#ffc799` — быть.
- X-7 (редизайн «Настроек»): план, токены, этапы и открытые решения —
  `docs/HISTORY.md` → «X-7». Новые патчи — `06-header-help`, `07-overview`, `08-display`,
  `09-display-preview`, `10-display-scale`, `11-night-light-dialog`; новый
  виджет — `shell/cc-overview.*`; токены — секция
  `[settings]` в `theme/tokens.toml` и блок `@theme:settings-*` в `gtk.css`.
- Патчи Debian лежат в `debian/patches` внутри этого дерева — сначала смотреть, не
  правит ли Debian уже то же место.
- gschema: `data/org.gnome.nautilus.gschema.xml`; после установки —
  `gsettings list-recursively org.gnome.nautilus.preferences`.
- Диалог настроек: `data/nautilus-preferences-dialog.ui` (+ `gtk/nautilus-preferences-*.c`).
- Контекстные меню: `src/resources/ui/nautilus-files-view*.ui`, `nautilus-pathbar.c`.
- Поведение расширений nautilus-python: `python3-nautilus` (`Nautilus.MenuProvider`,
  `ColumnProvider`); **на отображаемое имя влиять не может** — поэтому и патч.
- Логи/диагностика: `nautilus -q` затем запуск из терминала `nautilus` (stderr виден);
  `journalctl --user -b | grep -i nautilus`.
- Снимок окна на Wayland — `tools/shot.sh` (приложение под `GDK_BACKEND=x11
  GSK_RENDERER=cairo`, снимается `import`'ом); рецепт — `docs/HISTORY.md`
  → «Проверка вида на Wayland».
- DConf-дамп настроек Nautilus для откатa: `dconf dump /org/gnome/nautilus/ > nautilus.dconf`.

## Правила работы в этом проекте

- Сначала read-only: `git log/status/diff`, `grep` по исходнику, `strings`, `gsettings get`.
- Любая сборка/установка — после подтверждения: `sudo apt-get build-dep nautilus`,
  `dpkg-buildpackage`, `dpkg -i`, `apt-mark hold`, `nautilus -q`.
- Не удалять `debian/` и не пересоздавать дерево молча: в нём debian-патчи.
- Коммиты — по одной теме, русским сообщением, как в `git log`.
- Правки вида — через `theme/tokens.toml`, не через `gtk.css` внутри блока
  `@theme:begin` и секции 4: `make theme` их перезапишет.
- Не трогать `midmove`/`headbat` без прямой просьбы: они работают и не связаны с Nautilus.
- Сессия с 2026-12-11 — **Wayland**: X11-only утилиты (`midmove`,
  `nautilus-refresh`) там не работают, новые фичи проектировать под Wayland;
  Nautilus-патчи в коде GTK и от типа сессии не зависят.
- Секретов в проекте нет; но `~/.cache/nautilus-custom` и `/tmp/opencode` не коммитить.
