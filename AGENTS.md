# gnome-tools — контекст для агента

Проект: **gnome-tools** (каталог `~/x11-tools`, git, лицензия MIT; переименован из
`x11-tools` 2026-12-11, каталог и GitHub-репозиторий намеренно оставлены прежними).
Небольшие утилиты и патчи для Debian 13 +
GNOME 48.7 / mutter 48.7. **С 2026-12-11 сессия — Wayland** (NVIDIA 550,
`nvidia-drm.modeset=1` + `NVreg_PreserveVideoMemoryAllocations=1`); X11 доступен
переключением: `~/debian-assistant/scripts/gdm-session.sh x11`. Часть утилит
X11-only — см. «Статус в Wayland» ниже. Подробности по каждой
утилите — в `README.md` и в `README.md` внутри каталогов; здесь — то, что нельзя
вывести из кода: состояние системы, принятые решения, критика и план.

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

### Аудит Wayland-нативности (2026-12-11, задача «Wayland»)

Проверено живьём на этой сессии (`XDG_SESSION_TYPE=wayland`, GNOME 48.7):

| Что | Как проверено | Результат |
| --- | --- | --- |
| `nautilus-refresh` (пункт «Обновить») | расширение `~/.local/share/nautilus-python/extensions/nautilus_refresh.py` совпадает с репозиторием (`diff -q`), в нём `RELOAD_ACTION = "slot.reload"` | Wayland-путь рабочий, XTest-бинарник — только fallback |
| Nautilus — наша сборка | `strings /usr/bin/nautilus \| grep -cE 'show-place-\|Show in Sidebar'` → 2; `hidden-places` → 7 URI | сборка на месте, ключ жив |
| Nautilus в работе | окна не открыто, в журнале `grep -iE 'error\|critical'` по nautilus — пусто | ошибок нет |
| Blur my Shell | `gnome-extensions info` → 78, ACTIVE; `journalctl --user -b \| grep -i blur` по error/warn — пусто; `[applications] static-blur=true`, whitelist `org.gnome.Nautilus`, `TelegramDesktop`, `kitty` | на Wayland работает, ошибок в журнале нет |
| Тема Shell | `org.gnome.shell.extensions.user-theme name` → `kitty-glass-shell` | пережила переезд на Wayland |
| `headbat` | процесс жив (autostart), от сессии не зависит (HID + appindicator) | работает |
| `micmon` | `make check-control-center` → «micmon status: loopback выключен» | работает |
| `flameshot` | по прежним проверкам идёт через портал (`flameshot gui` → диалог портала); в этом аудите не перепроверялся | работает без X11 |
| Скриншот всего экрана без диалога | `gdbus call … org.freedesktop.portal.Screenshot.Screenshot "" "{'interactive': <false>, 'modal': <false>}"` — файл появляется в `~/Pictures/Screenshot-<N>.png` (имя с суффиксом, а не фиксированное `Screenshot.png`) | стенд для проверки вида на Wayland; окно конкретного приложения так не снять |
| `evshot` | в коде `XDG_SESSION_TYPE=wayland` → выход; autostart остался, процесс не висит | на Wayland не нужен |
| `midmove` | работает патчем mutter `+our2`; XTest-бинарник из автозапуска всё ещё стартует (PID есть) и на Wayland ничего не делает — это осознанный запас для X11-сессии | функция работает |
| `gnome-control-center`, патчи Nautilus | снимки под Xvfb/XWayland — это только стенд проверки, приложение от типа сессии не зависит | работает |

**Что осталось «мёртвым грузом» (не функции, а запасные пути):**

1. Расширение Shell `midmove/wayland/midmove@hatebyfate` — установлено, выключено
   (`INACTIVE`), на 48.7 не работает (см. выше); держится в репозитории как история
   подхода. Удалять — только по решению пользователя.
2. Автозапуск `midmove.desktop` и `evshot.desktop` на Wayland бесполезен: `evshot`
   сам выходит, `midmove` висит без работы. Guard по `XDG_SESSION_TYPE` в сами
   бинарники не добавляли: `midmove` — рабочий X11-путь, а правило проекта —
   не трогать его без прямой просьбы.
3. `nautilus-refresh` (XTest-бинарник) — запасной путь для Nautilus < 48.3.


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

## Состояние на 2026-12-10 (проверено)

- Установлено `nautilus` / `nautilus-data` / `libnautilus-extension4` версии
  **48.3-2+our12** — наша сборка (2026-12-10, окно настроек вместо поповера
  «⋯», «Столбцы списка», переключение вкладок с анимацией, клик по пустому
  месту шапки или сайдбара закрывает поиск, закрытое окно настроек не
  превращается в «зомби»). `make check-nautilus` проходит 13/13,
  `hidden-places` содержит 7 URI (`starred`, `Videos`, `Music`,
  `Pictures`, `x-network-view`, `Documents`, `recent`). `gir1.2-nautilus-4.0`
  остаётся `48.3-2` — у него зависимость `>= 43~beta`, это нормально.
- `deb-src` включён (trixie, security, updates, backports), `libgtk-4-dev` и
  `libadwaita-1-dev` стоят — сборка возможна без доустановки.
- `apt-mark showhold` — **выставлен**: `nautilus`, `nautilus-data`,
  `libnautilus-extension4`. `apt upgrade` больше не вернёт стоковый Nautilus;
  обновления безопасности ставить вручную (`make unhold-nautilus` → сборка → `hold`).
- Каталог сборки по умолчанию `~/.cache/nautilus-custom` (был `/tmp/...`, чистился
  перезагрузкой). Там лежит исходник 48.3, патченный до `+our12`, и `.deb`;
  пересборка занимает ~10 мин без `apt source`.
- Свободно на `/`: 46 ГБ. GNOME Shell 48.7, `XDG_SESSION_TYPE=wayland`
  (с 2026-12-11; X11 — `scripts/gdm-session.sh x11` в `~/debian-assistant`).
- **2026-12-10, вечер:** пересборка с `nautilus-toolbar-layout` (шапка: история и путь
  слева, поиск справа). Версия пакета та же `48.3-2+our1` — по `dpkg -l` эту пересборку
  от предыдущей не отличить, смотреть `nautilus-custom/BUILT` и дату файла `.deb`.
- **2026-12-10, ночь:** единая шапка на всё окно (`02-single-topbar.patch` +
  `03-app-menu.patch`): у сайдбара больше нет своей `AdwHeaderBar`, меню «⋯» переехало
  в общую полосу, сайдбар — плавающая карточка. Версия `48.3-2+our2`; суффикс
  теперь переписывается в `rebuild.sh` (`OUR=+our2`), чтобы по `dpkg -l` было видно
  новую пересборку.
- **2026-12-10, утро (после ночи):** `04-header-tweaks.patch` — «⋯» → шестерёнка,
  кнопка режима без «▾» (меню «Параметры отображения» вырезано). Версия была
  `+our2`. CSS-правки (стрелки, ширина пути, поиск) живут в
  `~/.config/gtk-4.0/gtk.css`, в репозиторий не входят. После удаления «▾»
  сортировка/размер/скрытые остались только на клавишах и в контекстных меню.
- **2026-12-10, ещё позже:** `05-search-pill.patch` — версия `+our3`. Поиск справа:
  круглая лупа разворачивается в пилюлю с полем ввода, путь на это время
  убирается (страница `search` стека `toolbar_switcher` пустая); клик мимо поля
  закрывает поиск (`GtkEventControllerFocus::leave` на `search_container` →
  `nautilus_window_slot_set_search_visible(FALSE)`, функция стала публичной).
  Пилюля пути — по содержимому: `halign=start` + `propagate-natural-width` +
  `max-content-width=520` в `nautilus-pathbar.c`. Стрелки — одна общая пилюля.
- **2026-12-10, версия `+our4`:** `06-search-icon.patch` — значок поиска заменён
  на обычную лупу `system-search-symbolic` (кнопка в шапке и префикс открытого
  поля), вместо `nautilus-folder-search-symbolic` («папка с лупой»). Иконка
  большого статуса «ничего не найдено» (`nautilus-files-view.c`) намеренно
  оставлена прежней.
- **2026-12-10, версия `+our6`:** анимации переходов. В окне настроек —
  `crossfade` 180 мс между разделами (`03-stack-transition.patch`); в
  `~/.config/gtk-4.0/gtk.css` — раздел 4: `transition` на цвет/тень/opacity
  у сайдбара, строк файлов (только hover), крошек, кнопок шапки, рамки поиска.
  Правило: `transition` по событию — можно (в простое 0 %), бесконечные
  `@keyframes` — нельзя (см. «лава» ниже). Выделение строк файлов не
  анимируется: Ctrl+A на 5 000 файлов = 5 000 переходов разом.
- **2026-12-10, версия `+our7`:** «Столбцы списка» в окне настроек
  (`nautilus-list-columns`). Переключатели Size/Modified/Type/Owner/Group/
  Permissions/Detailed Type/Accessed/Created/Recency пишут массив
  `org.gnome.nautilus.list-view default-visible-columns` (порядок — из
  `default-column-order`), «Имя» всегда включено: без него нет значка,
  отступов, дерева папок и растягивания на ширину. «Звезда» в набор столбцов
  не входит (list view добавляет её принудительно), для неё новый ключ
  `show-star-column` (bool, `true`) и подписка `changed::` — скрывается сразу,
  в открытых окнах. Per-folder метаданные по-прежнему главнее; сейчас их нет
  ни в одной папке, поэтому переключатели действуют везде.
- **2026-12-10, версия `+our8`:** переключение вкладок анимировано
  (`nautilus-toolbar-layout/08`): новая страница въезжает справа — `opacity`
  0.55→1 и `transform: translate(14px)` за 170 мс `ease-out`. Классы
  `tab-switch-a/b` ставит `nautilus-window.c` в `notify::selected-page`
  (два класса — повторный запуск одной и той же CSS-анимации не срабатывает),
  сами `@keyframes` — в `src/resources/style.css` приложения: его грузит GTK
  по `g_application_set_resource_base_path`, а `transform` в API виджета GTK 4
  нет — только CSS (проверено: 100 px за 10 с в тестовом окне). Первую
  страницу не анимируем: окно в этот момент ещё не отрисовано, его открытие
  анимирует mutter. `style.css` не сжат, поэтому `strings` его видит —
  проверка в `check.sh` по `nautilus-tab-switch-a`.
- **2026-12-10, версия `+our11`:** клик по пустому месту сайдбара тоже
  закрывает поиск (`10-sidebar-blank-click.patch`): `GtkGestureClick` на
  `places_sidebar`; строки закрывали его и раньше, потому что забирают
  фокус, а фон карточки — нет. Перетаскивания в сайдбаре нет, поэтому
  проверка на drag не нужна. Версия `+our10` — только патч 09 (шапка).
- **2026-12-10, версия `+our12`:** закрытое окно настроек больше не превращается
  в пустой белый «зомби» (`nautilus-settings-window/05-preferences-lifecycle.patch`).
  Причина: `gtk_window_destroy()` снимает детей, но объект остаётся жив из-за
  внешних ссылок, а `g_object_add_weak_pointer` обнуляет указатель только на
  finalize — поэтому `settings_window != NULL` и следующий `app.preferences`
  делал `gtk_window_present()` над уничтоженным окном. GTK в журнал писал
  `A window is shown after it has been destroyed. This will leave the window
  in an inconsistent state.`, X-окно оставалось на экране белым и не отвечало
  ни на мышь, ни на `WM_DELETE_WINDOW` (проверено: окно файлов тем же сообщением
  закрывалось), новое окно не создавалось никогда — лечил только `nautilus -q`;
  за сессию таких записей накопилось 5. Теперь `hide-on-close=True`: закрытие
  прячет окно, кэш валиден, повторное открытие — один `present()` без пересборки
  разделов. Плюс страховка `gtk_window_get_child() != NULL` перед `present`:
  если окно уничтожили снаружи, weak pointer сбрасывается и окно строится
  заново. Проверка: `xwininfo` → `IsViewable` → (×) → `IsUnMapped` → `present` →
  `IsViewable`, счётчик `shown after it has been destroyed` не растёт.
- **2026-12-10, версия `+our10`:** `09-search-blank-click.patch` — клик по
  пустому месту шапки закрывает поиск. `GtkEventControllerFocus::leave` не
  срабатывал: фон шапки (`windowhandle`) фокус не забирает, поле оставалось
  в фокусе. Теперь `NautilusToolbar` держит `GtkGestureClick` (bubble-фаза):
  нажатие вне `search_container` запоминается, отпускание закрывает поиск
  через `nautilus_window_slot_set_search_visible(FALSE)`, но только если это
  клик — `gtk_drag_check_threshold` отсекает перетаскивание окна за шапку.
  Кнопки шапки жест не получает (они claim'ят нажатие и без того закрывают
  поиск focus-leave'ом), пилюля поиска и её поповеры — тоже. Новых строк и
  gresource-маркеров патч не добавляет, поэтому `check.sh` его не видит:
  наличие кода проверяется по `search_blank_press` в исходнике и по
  отладочным символам (`nautilus-dbgsym`: `on_toolbar_pressed`,
  `on_toolbar_released`).
- **2026-12-10, день:** скроллбары (секция 5 `gtk.css`). У overlay-скроллбара
  темы Fluent в состоянии `.hovering` была сплошная плашка `rgba(60,60,60,.9)`,
  а ползунок — 6 px / 16 % белого: как только курсор над списком (почти всегда),
  вдоль правого края висела серая колонка. Плашка погашена, ползунок — «пилюля»
  в палитре: 5 px `#e9e9ee` 15 % в покое, 8 px `#ffe7d2` 30 % на hover,
  янтарь `#ffc799` 65 % при перетаскивании; trough прозрачный, без рамок.
  Правило глобальное для GTK4 (тема общая), GTK3/Firefox не трогает. В покое
  скроллбар скрыт — это штатный overlay-режим GTK, CSS его не удерживает.

- **2026-12-10, X-5 шаг 1 (управляемая тема):** в `theme/tokens.toml` появились
  секции `[alpha]` (window/chrome/sidebar/card/menu/panel/terminal), `[rim]`
  (контурный свет), `[motion]` (fast/base/slow, ease, enabled) и `[metrics]`.
  `gen.py` понимает выражения `rgba(bg, alpha.window)`, `rgba(accent, 0.14)` и
  `gradient:card`; при alpha = 1.0 `rgba` сводится к `#hex`, поэтому плотный вид
  не изменился. В `~/.config/gtk-4.0/gtk.css` есть генерируемый блок
  `@theme:begin … @theme:end`: производные `@define-color theme_*`, фон окна
  из `[alpha].window`, 1px-кромка `popover > contents` из `[rim]`, и **вся
  секция 4 (переходы) теперь генерируется из `[motion]`** — ручная секция
  удалена, правки переходов только через токены. kitty `background_opacity`
  переехал из `kitty.conf` в `theme.conf` (`[alpha].terminal`); панель и акцент
  Shell больше не строки в токенах, а вычисляются из `[alpha].panel` и `accent`.
  Стекло включается одним числом: `[alpha].window = 0.92` (blur в Blur my Shell
  → Applications уже включён). Проверено: `make theme-check` = 0, генератор
  идемпотентен, Nautilus стартует без ошибок CSS (только давнее
  `AdwTabBar … min height -3`).
- **2026-12-10, X-5 шаг 2 (стекло включено):** `[alpha]` — `window 0.92`,
  `chrome 0.92`, `menu 0.95`, `terminal 0.94`; `sidebar`/`card` оставлены
  `1.0` (плотная подложка под текстом). Окно, шапка и kitty полупрозрачны,
  под ними blur. **На X11 у Blur my Shell обязателен `static-blur=true`**
  в секции `applications`: без него blur-актёр остаётся за поверхностью и
  текст под окном виден резко (проверено на X11; на Wayland не проверялось). В `whitelist` добавлен `kitty`
  (было `org.gnome.Nautilus`, `TelegramDesktop`). Поповеры Shell приведены
  к токенам: `rgba(31, 31, 31, 0.95)` и кромка `rgba(255, 199, 153, 0.16)`
  (панель уже была `rgba(bg, 0.72)`); `check_shell` теперь сверяет и их.
  CPU в простое: nautilus 0 %, gnome-shell 0 %.
- **2026-12-10, X-4 (быстрые настройки):** `just-perfection` — скрыты «Ночной
  свет», «Режим полёта» и подсветка (`quick-settings-night-light`,
  `quick-settings-airplane-mode`, `quick-settings-backlight` = false), в QS
  остались «Проводное», «Режим производительности», «Тёмный стиль».
  Прозрачность разведена: `[alpha].shell_menu = 0.88` (под поповерами Shell
  `blur-menus` размывает фон), а `[alpha].menu = 1.0` — у GTK-поповеров и меню
  Firefox blur под ними нет, при 0.88 сквозь меню читался текст файлов.
  Заодно поправлен селектор: тема красит поповеры правилом
  `popover.background > contents` (#2d2d2d), в gtk.css теперь тот же селектор,
  иначе правило темы перебивало наше. Плотность QS переехала в токены —
  `[metrics].qs_radius 20px`, `qs_padding 10px`, `qs_spacing 10px`,
  `qs_toggle_radius 12px`; генератор пишет их вместе с фоном поповеров и
  кромкой в блок `@theme:shell-begin … @theme:shell-end` в конце
  `gnome-shell.css`, тема перечитывается переключением
  `org.gnome.shell.extensions.user-theme name` (туда-обратно).
  **Не работает:** `Alt+F2` → `r` в GNOME 48 — «Команда не найдена»;
  `systemctl --user restart org.gnome.Shell@x11.service` — «dependency only»
  (на Wayland это `org.gnome.Shell@wayland.service`).
  Осталось: подпись «Режим производительности» обрезается самой оболочкой —
  лечится только QST или отказом от переключателя (кандидат в X-3).

- **2026-12-10, X-4b (вид QS, задача 31):** два коммита — `ccb81e5`
  (плитки/слайдер из токенов) и `becbd26` (форма под Control Center).
  Токены: `[alpha].qs_tile 0.07`, `qs_tile_hover 0.12`, `qs_active 1.0`,
  `qs_active_hover 1.0`, `qs_icon 0.12`, `qs_icon_active 0.9`;
  `[metrics].qs_toggle_width 15em`, `qs_toggle_height 6.2em` (плитка ~2:1,
  как в CC), `qs_icon_size 1.35em`, `qs_icon_pad 13px`,
  `qs_slider_height 10px`, `qs_handle_radius 8px`, `qs_toggle_radius 20px`,
  `qs_padding 12px`, `qs_spacing 12px`, `qs_radius 28px`.
  `gen.py` → `shell_region()`: включённая плитка — **сплошной янтарь**
  `#ffc799` с тёмным текстом `#1a1a1a`; выключенная — белое стекло 7 %;
  значок — **в белом кружке** (`padding` + `border-radius: 999px` на
  `.quick-toggle-icon`); сплит-кнопка (`quick-toggle-has-menu`) ограничена
  той же шириной, иначе вылезала за экран; слайдер — высокая пилюля
  с янтарным заполнением; фокус янтарный.
  **Грабли (важно):** Blur my Shell перекрашивал элементы QS своим CSS
  (`bms-popup-background-transparent .quick-toggle:checked { ... !important }`),
  плитки были системного жёлтого `#c88800`, и `!important` в теме не помогал.
  Лечится ключом расширения `popup preserve-shell-theme=true` (blur
  остаётся, стили элементов не трогаются):
  `gsettings --schemadir ~/.local/share/gnome-shell/extensions/blur-my-shell@aunetx/schemas
  set org.gnome.shell.extensions.blur-my-shell.popup preserve-shell-theme true`.
  **Состояние:** проверено скриншотом до `becbd26`: высокие плитки и кружки
  работают, но правая сплит-плитка обрезалась, а «Тёмный стиль» уходил
  в «Тёмный ст…». В `becbd26` ширина 15em и ограничение сплита — **глазами
  ещё не проверено**: после серии перезагрузок темы QS перестал открываться
  по `Super+S` (нужен перезапуск сессии).
  **Не сделано:** мозаика, медиаплеер и круглые кнопки, как в референсе, —
  CSS этого не умеет, нужен QST или своё расширение (см. карточку проекта
  `~/debian-assistant/projects/cards/gnome-tools.md` → «X-4b»). Третья плитка
  («Тёмный стиль») оставляет пустую ячейку — вариант вернуть «Ночной свет».
  **В дереве:** незакоммиченные правки второй сессии (X-6 в `AGENTS.md`,
  `[gtk4.assets]` в `tokens.toml` и `accent_assets_rules` в `gen.py`) —
  не коммитить их вместе с QS.
- **2026-12-10, X-1 (прослушивание микрофона) — сделано.** Факты, на которых
  всё построено: стоит `gnome-control-center` **1:48.4-1~deb13u1**, но версия
  `cc-input-panel` из плана существует только в **GNOME 49**; в 48.4 панель
  звука одна — `panels/sound/cc-sound-panel.{ui,c}`, группа `input_group`.
  Панели собраны в **один** бинарник `/usr/bin/gnome-control-center`.
  `libpulse-dev` и `libpulse-mainloop-glib` уже стоят, PipeWire 1.4.2 +
  `pipewire-pulse` понимает `module-loopback` (проверено `pactl`).
  Сделано:
  1. `micmon/` — своя C-утилита на libpulse (без GLib): `on/off/toggle/status`,
     грузит `module-loopback` с маркером `source_output_name=mic-monitor
     sink_input_name=mic-monitor latency_msec=50`, `off`/`status` ищут модуль по
     маркеру, чужие loopback не трогают; `on` идемпотентен; `status` — код 0/1.
     **Устройства не разрешаются в имена:** без `--source`/`--sink` аргументы
     не передаются, PipeWire линкует к текущему умолчанию и переключает при
     смене (`sink=`/`source=` — это `target.object`, жёсткая привязка;
     проверено на null-sink: sink-input сел на default-выход). Первая версия
     разрешала default через `pa_context_get_server_info` и пришпиливала —
     из-за этого loopback остался на HDMI после смены выхода на G435.
  2. Патч `gnome-control-center-custom/01-mic-monitor.patch`: в `input_group`
     после громкости — `AdwSwitchRow` (title/subtitle), в `.c` —
     `mic_monitor_row` и `g_spawn_sync` к `micmon` (абсолютный
     `~/.local/bin/micmon`, потом PATH; если утилиты нет — строка скрыта).
     Состояние при открытии берётся из `micmon status` **до** подписки на
     `notify::active`, иначе `set_active()` сам включил бы loopback.
     `02-po-ru.patch` — перевод; домен переводов в 48.4 —
     `gnome-control-center-2.0.mo`, не `gnome-control-center.mo`.
  3. `rebuild.sh`/`check.sh`/`make control-center|install-control-center|
     check-control-center|hold|unhold`; версия `1:48.4-1~deb13u1+our1`,
     `gnome-control-center` и `-data` на hold. `make check-control-center` —
     6/6. **Грабли:** `g_spawn_sync` нельзя звать с `G_SPAWN_STDOUT_TO_DEV_NULL`
     и указателем на stdout одновременно (GLib CRITICAL, переключатель не
     работает) — поймано по stderr панели. **Проверка GUI:** клик XTest-ом
     (`XTestFakeButtonEvent`) срабатывает, только если окно Настроек сверху:
     чужое окно в фокусе молча забирает клик (`xprop -root
     _NET_ACTIVE_WINDOW`, поднять — повторный `gnome-control-center sound`).
     Проверено кликом: включение → модуль `536870917` с маркером, выключение →
     модуль исчез, переключатель вернулся; stderr без предупреждений micmon.
     Снимки окна — `import -window <id>`; в 48.4 предупреждения GtkImage про
     baseline — стоковые, не наши.

- **2026-12-11, mutter `+our2` (midmove для Wayland):** стоит `48.7-0+deb13u1+our2`
  — `mutter-custom/` с двумя патчами (средняя кнопка над kitty двигает окно;
  отпускание средней завершает drag). `make check-mutter` — 10/10, четвёрка
  пакетов на hold, `BUILT` — 2026-12-11 13:44. Подробности и откат — раздел
  «mutter-custom — midmove для Wayland».

**Важно про проверку окна настроек:** в gresource этот `.ui` объявлен
`compressed="true"`, поэтому `strings /usr/bin/nautilus` его НЕ видит — ни
`settings-card`, ни `transition-type`. Смотреть так:

```sh
cp /usr/bin/nautilus /tmp/n
objcopy --dump-section .gresource.nautilus=/tmp/n.gresource /tmp/n
gresource extract /tmp/n.gresource \
    /org/gnome/nautilus/ui/nautilus-preferences-dialog.ui | grep -n 'transition-type'
```

## Что уже закрыто (2026-12-10)

| Было | Стало |
| --- | --- |
| версия пакета не отличалась от Debian | `debian/changelog` получает `+our2` автоматически |
| `SRC=$WORK/nautilus-48.3` зашит | поиск `nautilus-<версия>` + `sort -V` |
| сборка в `/tmp` | `~/.cache/nautilus-custom` (или `WORKDIR=…`) |
| частичный патч ловился глазами | проверка `*.rej` → сборка падает |
| проверки только в README | `nautilus-custom/check.sh` + `make check-nautilus` |
| `dpkg -i` по маске мог поставить старый .deb | ставится ровно `nautilus_${ver}` и `nautilus-data_${ver}` |
| не видно, против чего собрано | `nautilus-custom/BUILT` (версия + дата), пишется при сборке |
| `apt upgrade` сносил сборку | `make hold-nautilus` — пакет зафиксирован |
| мёртвый груз: `nautilus-labels/`, `nautilus-menu/` | удалены (2026-12-10) — их работу делает сборка |
| `dpkg -i` сбрасывал `hold` (селект снова `install`) | `rebuild.sh install` возвращает hold сразу после установки |
| на чистом дереве `05-po-ru-labels.patch` падал: тот же хунк уже был внутри `01-places-hide.patch` | дубликат убран из places-hide, 05 применяется отдельно (проверено на чистом дереве) |
| «плашка» ~58 px под списком: пустая нижняя панель окна | это наш gtk.css: правило `.nautilus-window windowhandle` било и по `windowhandle` нижней панели (`.bottom-bar`) — сужено до `toolbarview > .top-bar windowhandle` |
| стрелки истории ‹ › в шапке не видны | два наших правила гасили их до ~0.1 (`color 0.30` × `opacity 0.32`); теперь 0.45 × 0.85 |
| путь центрирован, поиск в середине шапки | `nautilus-toolbar-layout`: путь и история в группе `start`, поиск в `end` |
| окно дёргается при открытии (и при закрытии окна настроек поверх него) | это `gtk.css`, а не сборка: `box-shadow: none` на `.nautilus-window`. GTK считает тень частью геометрии и пересчитывает extents уже после мапа — содержимое прыгает на кадр-два. Тень рисует тема; `border: none` и `border-radius: 12px` проверены бисекцией и безопасны |
| Nautilus в простое ест ~3% CPU с открытым окном | CSS-анимация фона (`.nautilus-window { animation: lava-drift … }`) держит frame clock GTK и перерисовывает окно ~60 раз/с при любом `steps()`: 600 шагов и 6 шагов — оба ~3%, без анимации — 0%. Фоновый градиент «лавы» оставлен статичным |
| серая колонка вдоль правого края списка | это плашка overlay-скроллбара темы в `.hovering`; секция 5 `gtk.css`: плашка прозрачная, ползунок 5 px / 15 % → 8 px / 30 % на hover → янтарь при перетаскивании |
| в окне настроек первая карточка обведена «прямоугольником» без скруглений | это не рамка карточки, а индикатор фокуса темы Fluent: `row.activatable:focus:not(:selected) { box-shadow: inset 0 0 0 2px alpha(currentColor, 0.08) }` (`fluent-dark.css`). Радиус строки в теме 4 px, у нашей карточки 16 px — обводка шла почти по прямой. Фикс в `nautilus-settings-window/settings.css`: строкам задан радиус карточки (`first-child`/`last-child` → 16 px), фокус перекрашен в янтарь `inset 0 0 0 2px #ffc799` (проверено на живом окне и на мини-репродьюсере) |
| окно настроек после закрытия висит пустым белым прямоугольником, не реагирует ни на мышь, ни на ×, `app.preferences` новое не создаёт — помогает только `nautilus -q` | `05-preferences-lifecycle.patch`: `hide-on-close=True` (закрытие прячет окно, кэш остаётся валидным) + проверка `gtk_window_get_child()` перед `gtk_window_present()` — указатель на уничтоженное окно сбрасывается, окно строится заново |

## Критика: что осталось

1. **Обновления безопасности — вручную.** Пакет зафиксирован, значит security-обновление
   Nautilus само не придёт: надо периодически смотреть `apt list --upgradable` и
   Debian security tracker, снимать hold, пересобирать на новой версии и ставить снова.
   `hold` после `dpkg -i` сбрасывается — `rebuild.sh install` ставит его обратно сам,
   при ручной установке `.deb` не забыть `make hold-nautilus`.
2. **Нет автоматики на смену версии Nautilus**: патчи проверены на 48.3, при 48.4
   их придётся перебазировать руками (скрипт упадёт на `*.rej` — это штатно).
3. **`BUILT` делает дерево грязным** после каждой сборки — это осознанно: файл
   фиксирует, что именно собрано, и коммитится вместе с правками.

## Критика: почему так, а не иначе

- Патчи применяются скриптом к свежему `apt source`, а не через `debian/patches`
  (quilt): проще читать и переносить, не нужно вести серию. Минус — `dpkg-source`
  не знает о патчах; для нашей задачи это не требуется (пакет не раздаётся).
- Свой файловый менеджер отклонён: см. «Что хотим сделать» → почему форк.

## Что хотим сделать (запрос пользователя)

Цель: довести Nautilus до состояния «конфетка» — внешний вид и поведение менять
по своему вкусу, но **без потери текущего вида и функционала**. Переписывание
файлового менеджера с нуля рассмотрено и отклонено: Nautilus 48 = GVfs (монтирования,
SMB/SFTP/MTP), трекер-поиск, thumbnailers, корзина, архивы, интеграция с
libadwaita/GNOME; свой менеджер на GTK4/Python дал бы похожий вид и ~20–30%
функционала. Форк пакета — единственный путь, дающий 100% совпадение, и он уже есть.

### Шаг A — гигиена (сделано 2026-12-10, кроме hold)

1. ✅ `debian/changelog`: версия `48.3-2+our2` — дописывается в `rebuild.sh`.
2. ✅ `sudo apt-mark hold` — `make hold-nautilus`, пакет зафиксирован.
3. ✅ `rebuild.sh`: `SRC` через поиск `nautilus-<версия>`, `WORK` по умолчанию
   `~/.cache/nautilus-custom`.
4. ✅ Проверка `*.rej` после патчей: сборка падает.
5. ✅ `make check-nautilus` → `nautilus-custom/check.sh` (7 проверок).
6. ✅ `nautilus-custom/BUILT` — версия + дата, пишется при сборке.

### Шаг B — `06-hide-extensions.patch` (главная фича)

Скрывать расширения в списке/сетке, как в Windows. **Самый рискованный патч из всех**,
потому что имя файла в Nautilus — это и есть отображаемое имя (`g_file_get_display_name`
для локальных файлов = имя на диске).

Что нужно тронуть (файлы **подтвердить по исходнику**, это гипотеза, а не факт):

```sh
grep -rn 'nautilus_file_get_display_name' src/ | head -40
grep -rn 'NAUTILUS_FILE_SORT_BY_DISPLAY_NAME' src/
ls src/ | grep -E 'name-cell|list-view|grid-view|file\.c|rename'
```

| Место | Зачем |
| --- | --- |
| `src/nautilus-file.c` | функция отображения имени (единая точка входа) + `compare_for_sort` по отображаемому имени |
| ячейки списка и сетки (`src/nautilus-name-cell.c` / `*-list-view.c` / `*-grid-view.c`) | чтобы имя рисовалось без хвоста |
| `src/resources/.../rename*.ui` + `nautilus-rename-file-popover.c` | переименование обязано править **полное** имя |
| поиск (`nautilus_file_matches_search_query`) | решить политику: искать по полному имени (тогда `.txt` находится, а обрезанное — нет, и наоборот) |
| диалоги конфликтов копирования | показывать полные имена, иначе «копировать поверх?» без имён бессмысленно |

Новые ключи в `data/org.gnome.nautilus.gschema.xml` (схема `org.gnome.nautilus.preferences`):

- `hide-known-extensions` — `b`, по умолчанию `false`;
- `hide-extensions-list` — `as`, набор известных расширений (`txt`, `pdf`, `png`, …);
- переключатель в «Параметрах» Nautilus.

Решения, которые надо принять до кода:

- **Все расширения или только известные?** «Только известные» безопаснее: `.tar.gz`,
  `.sh`, `.c`, `.deb` остаются видны, а `документ.pdf` → `документ`.
- **Что делать при коллизии:** `a.txt` и папка `a` дадут одинаковое «a». Варианты:
  показывать расширение при совпадении; показывать всегда для папок; не прятать
  ничего в папке с коллизией (§ решается по `GHashTable` имён в каталоге).
- **Многоточие:** `archive.tar.gz` → `archive.tar` (как Windows), а не `archive`.
- **Скрытые файлы:** `.bashrc` расширением не считать (точка первая — не расширение).

### Шаг C — косметика без пересборки

`~/.config/gtk-4.0/gtk.css` — скругления, отступы, плотность строк, шрифт имён,
цвет выделения, ширина сайдбара, скроллбары. Применяется сразу, откат — удалить файл.
Именно это даёт «конфетку» дешевле всего; код не трогаем.

Два ограничения, найденные бисекцией 2026-12-10 (подробности — в «Что уже закрыто»):
не ставить `box-shadow: none` на `.nautilus-window` (дёрганье при открытии) и не
анимировать фон окна (frame clock GTK → ~3% CPU в простое).

### Roadmap

| # | Задача | Риск | Время |
| --- | --- | --- | --- |
| 0 | ~~версия `+our2`, `SRC`/`WORK`, `apt-mark hold`~~ ✅ | низкий | сделано |
| 1 | ~~`*.rej`-проверка, `make check-nautilus`, `BUILT`~~ ✅ | низкий | ~30 мин |
| 2 | `gtk.css` — вид | нулевой | ~1 ч, итеративно |
| 3 | `06-hide-extensions.patch`: ключи + отрисовка + сортировка | **высокий** | 1–2 дня |
| 4 | переименование, поиск, конфликты, коллизии | **высокий** | 1–2 дня |
| 5 | ~~переключатель в «Параметрах»~~ ✅ раздел «Сайдбар» в новом окне | — | сделано |
| 6 | README, проверки, регресс-тест на следующей версии Nautilus | — | по обновлению |

## Задачи, план и карточки (2026-12-10)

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
- **План** — этот файл: раздел «Что хотим сделать» (Nautilus) и «GNOME-окружение»
  ниже. **Единственная карточка проекта** — внешняя,
  `~/debian-assistant/projects/cards/gnome-tools.md` (`projects edit gnome-tools`),
  в git она не входит.

### GNOME-окружение: задачи X-1…X-4 (2026-12-10)

Четыре запроса вне Nautilus. Порядок работ: X-2 → X-4 → X-3 → X-1 — от конфигов
к патчам системных пакетов.

| # | Задача | Решение | Риск |
| --- | --- | --- | --- |
| X-2 | одна тема: kitty, GTK, Shell, Qt, Telegram | ✅ токены + генераторы `theme/`; база `#101010`, телеграм отдельно | низкий |
| X-5 | стеклянная тема: полупрозрачные поверхности (alpha + blur) | alpha из токенов; blur — только Blur my Shell (mutter без blur); детали — в карточке проекта | средний |
| X-4 | вид быстрых настроек | сначала `just-perfection` + CSS shell-темы, затем QST (Shell 48/49) | низкий |
| X-3 | питание как на десктопе | ✅ сделано 2026-12-11: батарейные строки стоковый код скрывает сам (`has_batteries`), убран автосон — `14-power-desktop.patch`, `+our17`; профиль PPD `balanced`, `power-saver-profile-on-low-battery false` | низкий–средний |
| X-1 | прослушивание микрофона в Настройках | ✅ `micmon` (loopback) + строка «Прослушивать микрофон» в `cc-sound-panel`; пакет `+our1`, hold | высокий |
| X-6 | «Настройки» GNOME в оформлении окна настроек Nautilus | ✅ сделано: патчи 03–05, пакет `+our6`; подробно — раздел «X-6» ниже | средний |
| X-7 | полный UX/UI-редизайн «Настроек»: главная, дизайн-система, диалоги | ✅ этапы 0–4, пакет `+our16`; подробно — раздел «X-7» ниже | средний |
| X-8 | тема в Настройках: стекло, прозрачность | ✅ сделано 2026-12-11: helper `theme/tset.py` (`theme-tset`) + группа «Тема» в «Внешнем виде», `+our18` | средний |

**X-2 (тема) — сделано 2026-12-10.** Каталог `theme/`: `tokens.toml` (единственный
источник) + `gen.py` (stdlib, Python 3.11+) + README; цели `make theme`,
`theme-dry`, `theme-check`. Генератор пишет:

- `~/.config/kitty/theme.conf` (`include` в `kitty.conf`, старые цвета убраны);
- `@define-color` в `~/.config/gtk-4.0/gtk.css` и перекраску рампы в
  `gtk.css`/`fluent-dark.css`/`gtk-3.0/gtk.css` по таблице `[gtk.legacy]`;
- схему из 22 ролей `QPalette` для `qt5ct` (и `qt6ct` на будущее) +
  `color_scheme_path`/`custom_palette=true`;
- `vesper-palette.css` в профиль Firefox (`@import` из `customChrome.css`);
- shell-тему `kitty-glass-shell` только **проверяет** (панель
  `rgba(16,16,16,.72)`, акцент `255,199,153`) — она уже в палитре.

База выбрана **`#101010`** (kitty/Vesper), поэтому сине-серая рампа Fluent
(`#12151e…`, которую навязал `recolor-vesper.py`) переведена в нейтральную
с сохранением порядка светлоты; акцент и ANSI не менялись. Бэкапы —
`~/.cache/x11-theme-backups/<дата>/`. **Telegram** — задача X-2b: он рисует
своей палитрой, а полного шаблона `.tdesktop-palette` (все ключи) под рукой
нет; без него получим чёрные элементы.

**X-5 (стекло) — в работе 2026-12-10.** Курс: полупрозрачные поверхности во
всех приложениях, где это возможно (фон окна/панели с alpha, сайдбар и карточки
светлее, меню-стекло). Прозрачны только фоны: текст, списки файлов и поля ввода
остаются плотными. Полный список вытекающих (14 пунктов) — во внешней карточке
`~/debian-assistant/projects/cards/gnome-tools.md` → «Направление: стекло».
Ключевое:

- alpha добавляем в `theme/tokens.toml` (`[alpha]`), `gen.py` учим писать rgba;
- у mutter нет blur → либо Blur my Shell (панель/обзор/dash/окна по списку),
  либо плотный alpha (0.9+) без размытия;
- Nautilus — самое хрупкое место: скругления и тень уже ломали окно;
- Qt-окно темой прозрачным не сделать (`WA_TranslucentBackground` — в приложении);
- Firefox: панели/поповеры — можно, контент страниц — нельзя;
- kitty — `background_opacity`; без blur текст ложится прямо на обои;
- проверять CPU в простое (blur — шейдеры) и контраст текста.

X-1 и X-3 — один пакет `gnome-control-center`: одна сборка, один `apt-mark hold`.

Факты 2026-12-10: `Chassis: desktop`, батареи нет; PPD активен, профиль
`performance`; GNOME 48.7; QST поддерживает Shell 48/49; в
`~/.config/gtk-4.0/gtk.css` 1010 строк Vesper-перекраски, shell-тема
`kitty-glass-shell`. После X-2 цвета GTK берутся из `theme/tokens.toml`
(нейтральная рампа `#101010`), руками `gtk.css`/`fluent-dark.css` не правят.

## X-6 — «Настройки» GNOME в оформлении окна настроек Nautilus (записано 2026-12-10)

**Запрос пользователя:** «наши стандартные настройки должны быть вот такими» —
то есть `gnome-control-center` (Настройки GNOME) должен выглядеть как **наше окно
настроек Nautilus** (`nautilus-settings-window`), которое эталон: та же шапка,
карточка-сайдбар, заголовки секций, карточки-группы, янтарный фокус.

**Эталон — как выглядит (описание скриншота из чата 2026-12-10):**

- окно компактное (≈820×600), **одна шапка на всё окно**: слева пилюля
  «Настройки» (иконка + текст), справа кнопки `— □ ×`; промежуточных шапок нет;
- сайдбар — плавающая карточка со скруглением 16 px и отступами:
  заголовки секций «Настройки» / «Приложение» (0.85em, 600, opacity 0.55),
  строки с иконками, выбранная строка — янтарная плашка + вертикальная линия
  слева (`accent-line.png`);
- контент без шапки: заголовки разделов («Общие», «Подписи при виде сеткой»,
  «Столбцы списка») и карточки-группы 16 px; фокусная строка обведена янтарём
  2 px; поля-переключатели справа.

### Откуда брать код и значения

| Что | Файл |
| --- | --- |
| структура окна | `nautilus-settings-window/01-preferences-window.patch` (1239 строк) + `README.md` → «Структура окна» |
| CSS-эталон | `nautilus-settings-window/settings.css` (174 строки) |
| тот же CSS в живом виде | `~/.config/gtk-4.0/gtk.css`, блок `/* >>> nautilus-settings-window */` — правила 1:1, но с префиксом `.nautilus-window` |
| заголовки секций | патч 01: `row.heading-row` + `label.heading`; в коде — `nautilus-preferences-dialog.c` |

Ключевые значения эталона (повторять 1:1):

| Элемент | Значение |
| --- | --- |
| карточка сайдбара | `alpha(#ffffff, 0.045)`, радиус 16 px, margin `6px 10px 10px 8px`, padding 4 |
| строка списка | min-height 38 px, радиус 12, margin `3px 4px`, padding `0 14px` |
| выбранная строка | фон `alpha(#ffc799, 0.14…0.18)`, слева линия 3×20 px `#ffc799` |
| заголовок секции | 0.85em, weight 600, letter-spacing 0.02em, opacity 0.55 |
| группа-карточка | `alpha(#ffffff, 0.045)`, радиус 16, строки без своего фона |
| фокус строки | `inset 0 0 0 2px #ffc799` |
| контент | `preferencespage` и `preferencespage > scrolledwindow > viewport` прозрачные |

### Факты про gnome-control-center (наш пакет `1:48.4-1~deb13u1+our18`, hold)

- исходник: `~/.cache/gnome-control-center-custom/gnome-control-center-48.4`
  (патчи — `gnome-control-center-custom/*.patch`, там же `rebuild.sh`,
  `check.sh`, `BUILT`); версия `+ourN` переписывается в `rebuild.sh`.
- окно: `shell/cc-window.ui` — `AdwApplicationWindow` 980×640 →
  `AdwNavigationSplitView`:
  - sidebar: `AdwNavigationPage` → `AdwToolbarView` (top: `AdwHeaderBar`
    с `search_button` и меню; top: `GtkSearchBar` + `search_entry`) →
    `GtkScrolledWindow` → `CcPanelList`;
  - content: `cc-window.c:146` `adw_navigation_split_view_set_content(...)` —
    ставит `CcPanel` (это `AdwNavigationPage`, см. `shell/cc-panel.ui`).
- список: `shell/cc-panel-list.ui`, оба `GtkListBox` с классом
  `navigation-sidebar`; строки — обычные `GtkListBoxRow` (grid, margin 12/6),
  **без CSS-классов**; `header_func` в `cc-panel-list.c` ставит между группами
  только `GtkSeparator` (порядок — в `panel_order`), **заголовков секций нет**.
- страницы панелей: **51** `.ui` с `AdwToolbarView` + `AdwHeaderBar`; шапку
  рисует `.ui` видимой страницы. На подстраницах libadwaita сама вставляет в
  эту шапку кнопку «назад» — **убирать шапки панелей нельзя** без потери
  навигации (в эталоне подстраниц нет).
- переводы: домен `gnome-control-center-2.0.mo` (не `gnome-control-center.mo`),
  наши патчи X-1/X-3 живут в той же сборке.
- сборка/установка: `make control-center` → `install-control-center` →
  `check-control-center` (6/6); после `dpkg -i` hold возвращается
  (`rebuild.sh install`), при ручной установке — `make hold`.
- откат: `make unhold` + `sudo apt install --reinstall gnome-control-center`.

### Этап 1 — CSS, без пересборки (план; сделано — см. ниже)

Файл `~/.config/gtk-4.0/gtk.css`, **вне** `@theme:begin…end` (генератор его
перезапишет) — либо, если правило общее, в `[theme_region]` через `gen.py`.
Откат — удалить блок; бэкап — `~/.cache/x11-theme-backups/`.

Селекторы (область — только Настройки, чтобы не задеть Nautilus):

```css
/* сайдбар: карточка вместо полосы (фон .sidebar-pane уже #131313 из токенов) */
.sidebar-pane list.navigation-sidebar { … card 16, margin, padding … }
.sidebar-pane list.navigation-sidebar > row { … 38 px, radius 12 … }
/* контент и карточки-группы */
preferencespage, preferencespage > scrolledwindow > viewport { background: none }
preferencesgroup list, preferencesgroup .boxed-list { … alpha(#fff,.045), 16 … }
preferencesgroup row:first-child/:last-child { border-radius: 16 }
/* фокус строки — янтарь */
preferencesgroup row.activatable:focus:not(:selected) { box-shadow: inset 0 0 0 2px @accent_bg_color }
/* шапку панели — в «заголовок раздела»: прозрачный фон, без рамки, текст слева */
```

Подводные камни:

- `preferencespage` / `preferencesgroup` — имена узлов libadwaita, проверять
  живьём (`GTK_DEBUG=interactive` или по факту применения);
- правила без префикса затронут все GTK4-приложения — если нужен только gcc,
  префиксовать классом окна (`window.background` недостаточно: он у всех),
  безопаснее — через отдельный стиль app-id не выйдет, поэтому принимать
  глобальность осознанно;
- шапку панели не убирать: на подстраницах в ней кнопка «назад».

### Этап 2 — патч «одна шапка» (план; сделано — см. ниже)

Новый патч `gnome-control-center-custom/03-single-topbar.patch`:

| Файл | Правка |
| --- | --- |
| `shell/cc-window.ui` | окно: `AdwApplicationWindow` → `AdwToolbarView` (top: `AdwHeaderBar` с пилюлей «Настройки», `search_button`, меню, кнопки окна; второй top: `GtkSearchBar`) → content: `AdwNavigationSplitView`; у sidebar-страницы остаётся только `GtkScrolledWindow`; `default-width/height` 820×600 |
| `shell/cc-window.c` | id не меняются (`split_view`, `panel_list`, `search_button`, `search_bar`, `search_entry`) — проверить `gtk_widget_class_bind_template_child` и bind'ы; при необходимости — заголовок/действия |
| CSS | пилюля «Настройки» как `.settings-title-pill` (радиус 999, `alpha(#fff,.055)`), но без префикса `.nautilus-window` |

Риск средний: трогаем шапку окна, но не 51 панель. Проверки:
скриншот окна (одна полоса, ширина 820), `make check-control-center`,
subpage-навигация (например, «Система» → подстраница, кнопка «назад»).

### Проверка вида на Wayland (иначе окно не снять)

Сессия — Wayland, и старый рецепт (`xwininfo` + `import -window`) работает
только для X11-клиентов. Что проверено 2026-12-11:

- `org.gnome.Shell.Screenshot.Screenshot`/`ScreenshotWindow` из терминала —
  `AccessDenied: … is not allowed` (вызов разрешён только своим клиентам Shell);
- `org.gnome.Shell.Eval` — `(false, '')`, на Wayland выключен;
- портал `org.freedesktop.portal.Screenshot` с `interactive=false` работает без
  диалога, но отдаёт **весь экран** (`~/Pictures/Screenshot.png`);
- поэтому проверяемое приложение поднимается через XWayland и снимается как
  раньше. Без `GSK_RENDERER=cairo` окно под XWayland на NVIDIA пропадает
  (`libEGL warning: egl: failed to create dri2 screen`).

```sh
# эталон для сравнения: наше окно настроек Nautilus
GDK_BACKEND=x11 GSK_RENDERER=cairo nautilus &
# цель: Настройки GNOME (один экземпляр: gcc — GApplication, второй запуск
# просто активирует первый, поэтому старый процесс надо погасить)
pgrep -f '^/usr/bin/gnome-control-center' | xargs -r kill
GDK_BACKEND=x11 GSK_RENDERER=cairo gnome-control-center display &
./tools/shot.sh Настройки /tmp/opencode/gcc.png          # ждёт окно, снимает import'ом
./tools/shot.sh Настройки out.png                        # повторно — тот же id
# свёрнутое окно (xdotool/wmctrl нет): XResizeWindow через libX11
id=$(xwininfo -root -tree | grep -i '"Настройки"' | awk '{print $1}' | head -1)
python3 - "$id" <<'PY'
import ctypes, sys
x = ctypes.CDLL("libX11.so.6")
x.XOpenDisplay.restype = ctypes.c_void_p
d = x.XOpenDisplay(None)
x.XResizeWindow(d, int(sys.argv[1], 0), 520, 640)
x.XFlush(d)
PY
# в снимке не должно быть синих ассетов Fluent
convert /tmp/opencode/gcc.png -format "%c" histogram:info:- | grep -cE '3281EA|1A73E8'   # 0
# и должен быть янтарь
convert /tmp/opencode/gcc.png -format "%c" histogram:info:- | grep -c 'FFC799'           # >0
```

Имя окна — «Настройки» (`xwininfo -root -tree | grep -i настройки`), id меняется
после каждого запуска. Тексты виджетов, если снимок не убеждает, читаются из
живого процесса (gdb + `gtk_label_get_label` по дереву `gtk_window_get_toplevels`),
это работало и без X11.

### Открытые решения (закрыты 2026-12-11)

1. Размер окна — **980×640** (как было по умолчанию).
2. Поиск — **пилюля в шапке** (этап 4).
3. Высота шапок панелей — **40 px** (было 44), шапка окна 54 px не менялась.
4. Заголовки секций — сделаны (этап 3).

По X-6 «Настройки» GNOME считаем оформление законченным; дальше — только
повторная сборка при обновлении пакета.

### Состояние на 2026-12-10 18:00

- **Сделано и проверено:** синие PNG-ассеты Fluent (ползунки, линия выбора,
   рамка фокуса) перекрашены в янтарь и генерируются из `[gtk4.assets]`;
   `.sidebar-pane` получает `#131313` из `[base].sidebar`; в окне «Настройки»
   синих пикселей 0, ошибок CSS в логе нет; Nautilus не задет.
- **Незакоммичено:** `theme/gen.py`, `theme/tokens.toml` (там же незакоммиченные
   QS-правки параллельной сессии), этот раздел `AGENTS.md`. Коммитить — по
   команде пользователя.
- **gcc пересобран** до `+our4` (2026-12-11) — этапы 2 (одна шапка),
  3 (заголовки секций) и 4 (поиск-пилюля) сделаны, см. ниже.

### Этап 1 (CSS) — сделано 2026-12-10, вечер

- **Область правил найдена и проверена пробой.** Окно gcc — `AdwNavigationSplitView`,
  его CSS-узел `navigation-split-view` (`gtk_widget_class_set_css_name` в
  `adw-navigation-split-view.c`); Nautilus 48 использует `AdwOverlaySplitView`,
  поэтому селектор `navigation-split-view …` его не задевает. Проба: временное
  `navigation-split-view .sidebar-pane { background-color: #ff00ff }` красило ровно
  колонку сайдбара (139 083 px). Важно: GTK4 не перечитывает `gtk.css` на лету —
  после правки нужен перезапуск приложения (`pkill -f '^gnome-control-center'`;
  шаблон без `^` бьёт и по оболочке, которая сама содержит это слово).
- **В `~/.config/gtk-4.0/gtk.css` появилась секция 6** (вне `@theme:begin…end`):
  сайдбар прозрачный (снята inset-линия libadwaita), `list.navigation-sidebar` —
  карточка `alpha(#fff,.045)` 16 px / margin 6-10-10-8 / padding 4, строки
  38 px / радиус 12 / margin 3-4 / padding 0-14, hover `.06`, выбор —
  `alpha(#ffc799,.13)` + `accent-line.png` 3×22 (файл уже лежит в
  `~/.config/gtk-4.0/nautilus/`); `preferencespage` прозрачные,
  `preferencesgroup list/.boxed-list` — карточка 16 px, радиусы строк 16/0,
  фокус `inset 0 0 0 2px #ffc799`; шапки панелей прозрачные без линии (высота
  не тронута — решение №4 открыто).
- **Проверено снимками** `import -window <id>`: янтарь `#ffc799` есть (56 px —
  линия выбора), синих `#3281ea/#1a73e8` 0, CSS-ошибок в stderr gcc нет; окно
  настроек Nautilus не изменилось (правила не пересекаются). Прокрутка в окне
  720×480 не даёт контенту просвечивать под прозрачной шапкой.
- **Незакоммичено:** секция 6 в `~/.config/gtk-4.0/gtk.css` (вне репозитория),
  этот раздел. Бэкап — `~/.cache/x11-theme-backups/2026-12-10/gtk.css`.
  Откат — удалить секцию 6 и перезапустить Настройки/Nautilus.
- **Осталось по X-6:** этап 3 — заголовки секций в сайдбаре; решения 1 (размер
  окна), 2 (поиск-пилюля), 4 (высота шапок) открыты.

### Этап 2 (одна шапка) — сделано 2026-12-10, вечер, пакет `+our2`

- Новый патч `gnome-control-center-custom/03-single-topbar.patch` (113 строк,
  только `shell/cc-window.ui`): окно получает `AdwToolbarView` → одна шапка
  `AdwHeaderBar` (`show-title=False`) с пилюлей «Настройки» (иконка
  `preferences-system-symbolic` + `GtkLabel`, класс `cc-title-pill`), кнопкой
  поиска и меню; кнопки окна справа добавляет сама libadwaita. Ниже — второй
  `top` (`GtkSearchBar`), дальше `AdwNavigationSplitView`. У sidebar-страницы
  шапка убрана (`GtkScrolledWindow` + `CcPanelList`). Id-ы `split_view`,
  `panel_list`, `search_bar`, `search_entry`, `search_button` не менялись —
  `cc-window.c` править не пришлось. CSS пилюли — `.cc-title-pill` в секции 6.
- **Дубль кнопок окна:** шапка панели внутри сплита по логике libadwaita
  (`update_start/end_title_buttons`) тоже считает себя краем окна и показывала
  свою тройку `— □ ×` под шапкой окна. Лечится CSS (без патча):
  `navigation-split-view headerbar windowcontrols { opacity: 0 }` — секция 6
  `gtk.css`. Без `.content-pane`: в свёрнутом окне (<550sp) панели живут в
  `navigation-view`, а не в `widget.content-pane`.
- **Проверено:** `make check-control-center` — 7/7 (добавлена проверка
  `cc-title-pill` в `/usr/bin/gnome-control-center`); снимки окна в обычном и
  свёрнутом (520×640) виде — одна тройка кнопок, «назад» на подстранице
  работает, поиск открывается; CSS-ошибок нет, 4 предупреждения GtkImage про
  baseline — стоковые (столько же было до патча).
- **BUILT:** `gnome-control-center 1:48.4-1~deb13u1+our2 2026-12-10`; `.deb` в
  `~/.cache/gnome-control-center-custom/`, оба пакета на hold.

### Этап 3 (заголовки секций) — сделано 2026-12-10, вечер, пакет `+our3`

- Патчи `04-panel-sections.patch` (126 строк, `shell/cc-panel-list.c`) и
  `04-po-ru-sections.patch` (16 строк, `po/ru.po`). `panel_order` переставлен
  по категориям GNOME (`X-GNOME-*Settings` из .desktop): Связь (wifi, network,
  wwan, bluetooth) → Устройства (display, sound, power, mouse, keyboard, color,
  printers, wacom) → Персонализация (background, multitasking, notifications,
  search, wellbeing) → Учётные записи (applications, online-accounts, privacy,
  sharing) → Система (universal-access, system, reset-settings).
  `header_func` вместо `GtkSeparator` ставит `GtkBox.section-heading` с
  `GtkLabel.heading`; секция считается сравнением с предыдущей *видимой*
  строкой (`get_section_index`), а не по `panel_order`: часть панелей бывает
  скрыта (Wi-Fi, планшет), и первая панель секции — не первая в списке.
  В `cc-panel-list.c` добавлен `#include <glib/gi18n.h>` (в файле не было `_()`,
  `N_` в проекте не используется). Новые строки: Connectivity → «Связь»,
  Personalization → «Персонализация», Accounts → «Учётные записи» («Devices» и
  «System» уже были в po).
- **Грабли (важно):** карточка сайдбара (`list.navigation-sidebar`) перестала
  рисоваться после этапа 2. `gtk_widget_get_css_name` показывает
  `list.navigation-sidebar`, отступы из правила применяются, а заливка, рамка,
  inset-shadow и `!important` — нет: у GtkListBox внутри GtkViewport фон в этом
  окне не рисуется. Карточка перенесена на `viewport` (он красится): заливка
  `alpha(#fff,.045)`, radius 16, margin 6-10-10-8; список — прозрачный,
  padding 4. Проверялось пробой `viewport { background-color: #00ff00 }` —
  126 368 px, поле карточки 20 px видно.
- **Проверено:** `make check-control-center` — 9/9 (секции + перевод);
  снимок окна: 5 заголовков, панели в новых группах, карточка на месте,
  выбранная строка янтарная с линией.
- **BUILT:** `gnome-control-center 1:48.4-1~deb13u1+our3 2026-12-10`.

### Этап 4 (поиск-пилюля, высота шапок) — сделано 2026-12-11, пакет `+our4`

- Патч `05-search-pill.patch` (61 строка, `shell/cc-window.ui`): `GtkSearchBar`
  переехал из второго `top` `AdwToolbarView` в `AdwHeaderBar` (`child type="end"`),
  обёрнут в `GtkRevealer` (`slide-left`, `reveal-child` = `search_button.active`),
  сам бар — класс `cc-search-bar`, поле 240 px. Кнопка-лупа и меню — там же,
  справа; порядок `[лупа][пилюля][⋮][кнопки окна]`.
- **Грабли:** без `GtkRevealer` скрытый `GtkSearchBar` в шапке резервирует свою
  натуральную ширину (256 px), и лупа уезжала в середину шапки. Revealer
  в закрытом виде занимает 0 — лупа стоит вплотную к «⋮».
- **Высота:** шапки панелей 44 → 40 px (`navigation-split-view headerbar
  {min-height: 40px}`); шапка окна (54 px) вне сплита, её не трогает. Окно —
  980×640 (значение по умолчанию, менять не пришлось).
- **CSS:** `.cc-search-bar > revealer > box` — пилюля (`alpha(#fff,.055)`,
  radius 999, padding 0 10, высота 34); поле внутри без рамки, фокуса и
  собственного фона; при открытии — янтарная кромка
  `inset 0 0 0 1px alpha(#ffc799,.55)`. Всё в секции 6 `gtk.css`.
- **Проверено:** `make check-control-center` — 10/10; Ctrl+F открывает пилюлю,
  ввод фильтрует список («ыо» → «Результатов не найдено», кириллица — текущая
  раскладка X), закрытие возвращает лупу к «⋮» без пустого зазора.
- **BUILT:** `gnome-control-center 1:48.4-1~deb13u1+our4 2026-12-11`.

## X-7 — полный UX/UI-редизайн «Настроек» (записано 2026-12-11)

**Запрос пользователя:** превратить `gnome-control-center` из «набора параметров»
в современное приложение уровня коммерческих ОС. Сохранить все возможности и
категории, не допускать регрессий. Ориентир по визуальному языку — наше окно
настроек Nautilus (`nautilus-settings-window/settings.css`), а не стоковый GNOME.

**Что приложено к запросу:** один скриншот-вырезка из статьи с двумя примерами
настроек (светлый «Appearance settings» с профилем и карточками, тёмный «Desktop»
со списком групп). Второй скриншот (файловый менеджер + его настройки) в чат не
доехал; эталон берём из репозитория. Текущее окно снято живьём 2026-12-11 и
лежит в `gnome-control-center-custom/screenshots/2026-12-11-before.png` — это
точка «до» для сравнения.

### Что есть сейчас (факты)

- Установлен `gnome-control-center 1:48.4-1~deb13u1+our16`, оба пакета на hold.
  Патчи: `01-mic-monitor`, `02-po-ru`, `03-single-topbar`, `04-panel-sections`,
  `04-po-ru-sections`, `05-search-pill`, `06-header-help`, `07-overview`,
  `07-po-ru-overview`, `08-display`, `09-display-preview`, `10-display-scale`,
  `11-night-light-dialog`, `12-overview-lifecycle`, `13-search-index`,
  `13-po-ru-search-index`, `14-power-desktop`, `15-appearance-glass`,
  `15-po-ru-glass`.
- Окно: `AdwApplicationWindow` 980×640 → `AdwToolbarView` → одна `AdwHeaderBar`
  (пилюля «Настройки», лупа, «⋯» `open-menu-symbolic`, кнопки окна) →
  `AdwNavigationSplitView`; сайдбар — карточка с 5 секциями, 51 панель со своими
  `AdwHeaderBar` (на подстраницах там кнопка «назад» — убирать нельзя).
- Контент панели: центрированный заголовок в шапке, карточки-группы на всю
  ширину, значения справа. Главной страницы нет: при старте открывается
  последняя панель (`last-panel`), в живом окне — «Дисплей».
- Поиск ищет по названию, описанию и `Keywords` панелей из `.desktop`, но не по
  конкретным строкам настроек.
- Визуальные проблемы живого окна: сайдбар длиннее окна (карточка обрезается,
  скроллбар внутри), пустота под контентом, нет подзаголовка/статуса страницы,
  слабая иерархия «заголовок → группа → строка», «⋯» занимает видное место,
  но открывает только «Горячие клавиши / Справка / О программе».

### Цель и границы

Цель — **приложение**, а не список параметров:

1. главная страница «Обзор» с состоянием устройства, быстрым доступом и
   категориями;
2. страницы категорий с крупным заголовком, подзаголовком и логичными группами;
3. единая дизайн-система для всех 51 панели и диалогов;
4. поиск по конкретным настройкам, а не только по категориям;
5. адаптивность и проверенные состояния компонентов.

Границы: не переписываем навигацию gcc и не трогаем 51 панель без нужды; не
удаляем ни одной настройки; не добавляем Wayland-зависимостей; не оживляем
frame clock бесконечными анимациями (правило проекта); сборка/установка — только
с подтверждением.

### Информационная архитектура

Каркас: окно 1120×720 (мин. 780×540), шапка 56 px, сайдбар 248 px, контент —
колонка до 760 px с выравниванием влево. В сайдбар добавляется строка «Обзор»
над секциями; порядок секций не меняется: Связь → Устройства → Персонализация →
Учётные записи → Система.

**Обзор (главная, по умолчанию):**

- приветствие «Добрый вечер» + строка «hatebyfate · Debian 13 · GNOME 48»;
- карточка состояния: имя устройства, ОС, память, диск, профиль питания,
  пилюля «Обновления», действие «О системе»;
- быстрый доступ: 4 плитки — Сеть, Звук, Дисплей, Питание; иконка в кружке,
  название, текущее значение, шеврон; клик открывает панель (без дублирующих
  переключателей — один источник истины);
- категории: 5 карточек в сетке 2 колонки, в каждой 3–4 ходовых пункта и
  «Все настройки»; редкое остаётся в сайдбаре;
- нижняя тихая строка: «Обновления», «Сбросить настройки».

**Категория («Дисплей» как эталон):**

- заголовок 26/32 + подзаголовок + статус-чип `2560×1080 · 74,99 Гц`;
- карточка «Монитор»: превью 16:9, разрешение и частота, «Дополнительно»
  (ориентация, масштаб);
- карточка «Масштаб»: сегменты 100/125/150/200 + мини-превью;
- карточка «Ночной свет»: переключатель и расписание, клик — диалог;
- «Цветовой профиль» — свёрнутая вторичная группа внизу.

**Диалог («Ночной свет»):** `AdwDialog` 520 px, переключатель, расписание,
слайдер температуры с градиентным превью, подсказка «От заката до рассвета»,
«Отмена» / «Применить». Тот же ритм отступов, что у карточек.

### Дизайн-система

| Токен | Значение |
| --- | --- |
| фон / поверхность / карточка | `#0f1012` / `#141619` / `#191b1e` |
| hover / border / border_strong | `#202327` / `#262a2e` / `#34383d` |
| текст / вторичный / muted | `#eceef1` / `#a6abb2` / `#72777e` |
| акцент / accent_soft | `#ffc799` / `rgba(255,199,153,.13)` |
| success / danger | `#9ad6b0` / `#f08c8c` |
| радиусы | 8 контролы, 12 строки/плитки, 16 карточки, 20 диалоги, 999 пилюли |
| отступы | 4 / 8 / 12 / 16 / 20 / 24 / 32 / 40 |
| типографика | SF Pro Display 26/32, SF Pro Text 14/20, caption 12/16, значения `tnum`; fallback Cantarell |
| движение | 120 / 180 / 240 ms ease-out, только `transition` |

Палитра остаётся графитово-янтарной (Vesper), чтобы Настройки не выпадали из
остальной системы. Янтарь — только выбор, фокус, активный переключатель и
акцентная линия; статусные цвета — только для статусов.

Компоненты (переиспользуемые): каркас окна, сайдбар, заголовок страницы,
карточка/группа, строка настройки (заголовок + описание + контрол), switch-row,
slider-row, сегменты, dropdown, кнопки (primary/secondary/ghost/danger), поиск,
плитка быстрого доступа, карточка устройства, диалог, поповер, баннер/тост,
скроллбар. Состояния: hover +6 % белого, pressed +10 %, focus 2 px янтарь,
selected 13 % + линия 3 px, disabled 40 %, ошибка — красная кромка и текст.

Адаптив: ≥1000 px — полный каркас; 900–999 — сайдбар 240 px, плитки 3 в ряд;
<900 — сплит сворачивается (`AdwBreakpoint`, порог 900sp; при 550sp контент
обрезался), плитки 2–3 в ряд, карточки в одну колонку. В GTK CSS
медиазапросов нет: адаптив — брейкпоинты и сеттеры свойств, не CSS.

### Этапы

| Этап | Что | Патч/файлы | Риск |
| --- | --- | --- | --- |
| 0 | документация, карточка, задачи | `AGENTS.md`, внешняя карточка, Taskwarrior | нет |
| 1 | токены, компонентный CSS, «?» вместо «⋯» | `theme/tokens.toml`, `theme/settings.{css,py}`, `Makefile`, `06-header-help.patch` — ✅ `+our5` | низкий |
| 2 | главная «Обзор» по умолчанию | `07-overview.patch` + `07-po-ru-overview.patch`: `shell/cc-overview.{c,h,ui}`, `shell/meson.build`, `shell/cc-window.{c,ui}`, `po/ru.po` — ✅ `+our6` | средний |
| 3 | «Дисплей»: шапка страницы, статус, группы — ✅ `+our7`; превью монитора — ✅ `+our13`; «Масштаб» карточкой и ночной свет диалогом — ✅ `+our14` | `08-display.patch`, `09-display-preview.patch`, `10-display-scale.patch`, `11-night-light-dialog.patch` + CSS | средний |
| 4 | поиск по строкам настроек — ✅ `+our16` | `13-search-index.patch` + `13-po-ru-search-index.patch` | низкий |

**Этап 1 — сделано 2026-12-11, пакет `+our5`.** В `theme/tokens.toml`
добавлена секция `[settings]`: цвета ссылаются на `[base]`, чтобы окно не
выпадало из темы; отдельно заданы типографика (SF Pro Text/Display), радиусы,
отступы и круг иконки. Новый `theme/settings.py` подставляет значения в
`theme/settings.css` и дописывает управляемый блок
`@theme:settings-begin … @theme:settings-end` **в конец** `gtk.css`; `gen.py`
его не трогает, `make theme` вызывает оба генератора. В блоке — типографика
окна (пилюля, заголовок панели, заголовки групп, названия и пояснения строк),
кромка карточек, hover/focus, поиск-пилюля и переиспользуемые классы `cc-*`
(карточка, плитка, заголовок страницы, пилюля, значение) для «Обзора».
Руками блок не правят: меняются `[settings]` и `theme/settings.css`.

`06-header-help.patch` меняет у `GtkMenuButton` `open-menu-symbolic` →
`help-browser-symbolic` (кружок с вопросом; `help-about-symbolic` — это «i»)
и tooltip на «Справка»; меню (горячие клавиши / справка / о программе)
сохраняется. Проверено: `make check-control-center` — 11/11, CSS-ошибок в
stderr нет, Nautilus не задет; снимок —
`gnome-control-center-custom/screenshots/2026-12-11-stage1.png`.

**Этап 2 — сделано 2026-12-11, пакет `+our6`.** `CcOverview` — не панель и не
трогает `cc-panel-loader`: отдельный виджет (`shell/cc-overview.{c,h,ui}`),
который окно ставит контентом `AdwNavigationSplitView` до выбора панели.
Строится из `CcShellModel` (видимые панели, иконки, категории), поэтому
скрытые Wi-Fi/планшет не ломают карточки. Ссылки идут через существующий
`cc_shell_set_active_panel_from_id`; история и кнопка «назад» работают как
раньше. Данные карточки состояния: hostname, `g_get_os_info`, `sysinfo`,
`statvfs`, `pactl get-sink-volume`, `powerprofilesctl get` — без новых
зависимостей и без демонов в приложении.

Что появилось в окне:

- приветствие по времени суток, строка `hostname · OS`;
- карточка устройства: имя, ОС, память, диск, профиль питания, кнопка
  «О системе» (открывает `system`);
- четыре плитки: Сеть (connectivity), Звук (`pactl`), Дисплей (GdkMonitor),
  Питание (`powerprofilesctl`); значения обновляются при построении модели;
- пять карточек категорий из модели, первые 4 строки + «Ещё» с revealer;
- строка «Обзор» над секциями сайдбара; при возврате подсветка панели
  снимается через новый `cc_panel_list_unselect_all()`;
- `last-panel` больше не открывается при старте; его по-прежнему пишет
  `activate_panel`, а `gnome-control-center <panel>` и D-Bus работают;
- окно по умолчанию 1120×720; брейкпоинт сплита поднят с 550sp до 900sp,
  иначе на средней ширине контент обрезался; в свёрнутом окне «Обзор»
  получает шапку с кнопкой «назад», в широком она скрыта;
- карточка сайдбара перенесена с `viewport` на `ScrolledWindow`, поэтому
  длинный список больше не уезжает за нижний край окна.

Проверено: `make check-control-center` — 12/12, CSS-ошибок нет, предупреждений
`AdwToolbarView exceeds` нет; снимки — `screenshots/2026-12-11-stage2-overview.png`
и `...-stage2-collapsed.png`.

**Этап 3, шаг A — сделано 2026-12-11, пакет `+our7`.** Из двух вариантов
плана («полная перекомпоновка» / «сначала заголовок, статус и группы») выбран
второй: он даёт каркас дизайн-системы и ничего не ломает в виджетах, которые
создаёт C (`CcDisplaySettings`, arrangement).

- Патч `08-display.patch` (364 строки) — только «Дисплей», `po/ru.po` и его C:
  - `cc-display-panel.ui`: контент страницы стал
    `GtkScrolledWindow` → `AdwClamp` (760, tightening 680) → `GtkBox`
    (spacing 24, margin 28/28/24/32). Первый ребёнок — `display_page_header`:
    крупный заголовок «Дисплеи» (`.cc-page-title`), пилюля `display_status_chip`
    (`.cc-pill`), под ним подзаголовок `.cc-page-subtitle`. Ниже — прежние
    группы, теперь просто дети `GtkBox` (карточки те же: CSS
    `navigation-split-view preferencesgroup …` от страницы не зависит);
  - `displays_titlebar`: `show-title=False` — иначе «Дисплеи» дублировался бы в
    шапке; кнопка «назад» на узком окне остаётся;
  - `cc-display-panel.c`: `update_page_status_chip()` — «2560 × 1080 · 74,99 Гц»
    по режиму выбранного монитора (или первого активного), частота — через
    существующий перевод `"%.2lf Hz"`; вызывается из `rebuild_ui()`, пилюля
    скрыта, когда конфига нет или настройки дисплея запрещены;
  - группа одиночного монитора получила заголовок «Monitor» → «Монитор».
- Проверено: `make check-control-center` — **13/13** (новый маркер
  `display_status_chip`); снимки `screenshots/2026-12-11-stage3-display.png`
  (1120×720) и `...-stage3-narrow.png` (520×640): заголовок в контенте,
  шапка без дубля, пилюля с реальным режимом монитора, синих `#3281ea` 0,
  янтарь есть; CSS-ошибок нет, предупреждений `AdwToolbarView exceeds` нет.
- **Не сделано из шага A:** — (шаг A закрыт полностью).
- **Шаг B — в работе:** часть 1 (превью монитора) сделана, см. ниже; остались
  «Масштаб» отдельной карточкой и ночной свет как `AdwDialog` вместо подстраницы.
  Причина разделения: превью и масштаб строит C (`CcDisplaySettings`,
  `CcDisplayArrangement`), а `AdwDialog` меняет навигацию — каждое со своей
  проверкой.

### Этап 3, шаг B, часть 1 (превью монитора) — сделано 2026-12-11, пакет `+our13`

- Патч `09-display-preview.patch` (203 строки, `cc-display-panel.ui/.c`):
  в карточку «Монитор» (`single_display_settings_group`) первым ребёнком
  добавлен `GtkAspectFrame monitor_preview` → `GtkBox`-«экран» с
  `height-request 190` и `GtkLabel monitor_preview_label` под ним.
  `update_monitor_preview()` в C берёт режим выбранного (или первого активного)
  монитора, ставит `ratio = width/height` и подпись «<имя монитора> · 21:9»
  (`make_aspect_ratio_string`, допуск 0.06 по известным 32:9/21:9/16:9/16:10/5:4/4:3,
  иначе `%.2f:1`); вызов из `rebuild_ui()` рядом с `update_page_status_chip()`.
- **Грабли (важно):** `GtkAspectFrame` **не задаёт размер сам** — его `measure`
  просто делегирует ребёнку (`gtk/gtkaspectframe.c`), поэтому в вертикальном
  боксе он схлопывается в полоску по высоте текста. Рабочая схема: ребёнок
  (пустой `GtkBox` с `height-request`) задаёт высоту, кадр растягивается по
  ширине карточки (`hexpand`), а `obey-child=False` + `ratio` вписывают экран
  в пропорцию через `compute_child_allocation()`: 21:9 при карточке 664 px →
  экран 450×190, в свёрнутом окне 520 px → 339×143. Фиксированный
  `size_request` не годится: 440 px не влезали в свёрнутое окно.
- Внешний вид — только CSS в `theme/settings.css`: `.cc-monitor-bezel`
  (чёрная рамка с подбородком, радиус 10), `.cc-monitor-screen` (градиент из
  `@cc_text`), `.cc-monitor-led` (янтарная точка 5 px), `.cc-monitor-preview-label`
  (12 px, `@cc_text_muted`). Ассетов нет, палитра из `[settings]`.
- Проверено: `make check-control-center` — **14/14** (новый маркер
  `monitor_preview`); снимки `screenshots/2026-12-11-stage3b-preview.png`
  (1120×720) и `...-stage3b-narrow.png` (520×640): экран не вылезает за
  карточку, строки не обрезаются; синих `#3281ea` 0, янтарь есть; CSS-ошибок
  нет. **Мультимонитор:** карточка «Монитор» живёт на подстранице, превью там
  не показывается — ограничение известно, на этой машине один монитор.
- **Побочное наблюдение:** в двух запусках из десяти в журнале появляется пара
  `CRITICAL cc_overview_get_header: assertion 'CC_IS_OVERVIEW (self)' failed` +
  `gtk_widget_set_visible: assertion 'GTK_IS_WIDGET'` (этап 2, не B1; то же было
  на `+our10`, на `+our11`/`+our12` — нет; повторный запуск не воспроизвёл).
  Заведена отдельная задача, к превью отношения не имеет.

### Этап 3, шаг B, части 2–3 (масштаб карточкой, ночной свет диалогом) — сделано 2026-12-11, пакет `+our14`

- Патч `10-display-scale.patch` (67 строк, `cc-display-settings.ui/.c`):
  строки масштаба вынесены из общего `listbox` в свой `GtkListBox.boxed-list`
  (`scale_listbox`) — это вторая карточка внутри группы «Монитор». У этого
  монитора шесть поддерживаемых масштабов (100/125/150/175/200/250 %), поэтому
  `MAX_SCALE_BUTTONS` поднят с 5 до 6 — сегменты видны в обычном окне, combo
  остаётся для свёрнутого (`collapsed && num_scales > 2`). Карточка скрывается
  целиком при `num_scales <= 1`.
- Патч `11-night-light-dialog.patch` (146 строк, `cc-display-panel.ui/.c`):
  подстраница `tag="night-light"` удалена; в `<interface>` объявлен `AdwDialog`
  `night_light_dialog` (title «Ночной свет», `content-width` 560,
  `content-height` 460) с `CcNightLightPage` внутри `AdwToolbarView`/`AdwHeaderBar`
  — как у `cc-datetime-page.ui`, заголовок и × рисует libadwaita. Строка
  «Ночной свет» вместо `navigation.push` шлёт `activated`; в C —
  `on_night_light_row_activated_cb` → `adw_dialog_present (…, GTK_WIDGET (self))`
  и `gtk_widget_class_bind_template_callback` (без него шаблон колбэк не найдёт).
  Настройки применяются сразу, «Отмена/Применить» нет по существу.
- **Грабли (важно):** `AdwPreferencesPage` сообщает натуральную высоту меньше
  реальной (418 px против ~470), поэтому без `content-height` последняя строка
  «Цветовая температура» обрезалась краем диалога. 420 — мало, 460 — влезает и
  в 1220 px, и в 520 px ширины; в узком окне `content-width` ужимается сам.
- **Проверка вида — только Xvfb, не XWayland.** На живой сессии окно под
  XWayland часто перекрыто (браузер, Hiddify), а `import -window` в этом случае
  отдаёт затемнённый кадр; клики XTest уходят в верхнее окно, и кажется, что
  диалог «не открывается». Рабочий стенд:

  ```sh
  Xvfb :99 -screen 0 1600x1000x24 &
  DISPLAY=:99 GDK_BACKEND=x11 GSK_RENDERER=cairo gnome-control-center display &
  DISPLAY=:99 import -window <id> out.png     # окно целиком, без перекрытий
  ```

  Окно на Xvfb — 1120×720 по умолчанию, `XResizeWindow` из ctypes меняет размер;
  клики — `XTestFakeMotionEvent`/`ButtonEvent` по координатам относительно
  верхнего левого угла окна (`xwininfo`/`XTranslateCoordinates`). Приложение
  одно на сессию (GApplication), поэтому перед запуском гасить прежний процесс
  (`pkill -x gnome-control-c`; `pkill -f` по пути бьёт и по собственной
  командной строке — использовать `-x` или `gnome[-]control-center`).
- **Найдено попутно (к задаче 40):** CRITICAL
  `cc_overview_get_header: assertion 'CC_IS_OVERVIEW (self)' failed` +
  `gtk_widget_set_visible: assertion 'GTK_IS_WIDGET'` воспроизводится
  **при ресайзе** окна в свёрнутый режим — и на `+our14`, и на стоковом
  `+our13`; один раз под gdb это привело к SIGSEGV в `show_overview`
  (`cc-window.c:681`). Не связано с «Дисплеем», но задачу 40 стоит
  переформулировать: это не «2 запуска из 10», а путь сворачивания окна.
- Проверено: `make check-control-center` — **16/16** (маркеры `scale_listbox`,
  `night_light_dialog`); снимки `screenshots/2026-12-11-stage3b2-scale.png`,
  `...-stage3b3-night-light-dialog.png`, `...-stage3b2-narrow.png`,
  `...-stage3b3-narrow.png` (1220×820 и 520×700): сегменты и combo, диалог
  целиком, CSS-ошибок нет, 13 патчей применяются на чистое дерево без `.rej`.
- **BUILT:** `gnome-control-center 1:48.4-1~deb13u1+our14 2026-12-11`.

### Исправление «Обзора» (жизненный цикл страницы) — сделано 2026-12-11, пакет `+our15`

- Причина CRITICAL `cc_overview_get_header: assertion 'CC_IS_OVERVIEW (self)'`
  и SIGSEGV в `show_overview`: `adw_navigation_page_new()` по GIR отдаёт
  **плавающую** ссылку (transfer none), а не собственную. Когда контент
  `AdwNavigationSplitView` заменялся панелью, страница «Обзора» уничтожалась
  вместе с `CcOverview`, и `self->overview` / `self->overview_page` в
  `CcWindow` оставались висячими. Воспроизведено под Xvfb (старт
  `gnome-control-center display`, ресайз 1120→520), backtrace:
  `g_object_setv` (сеттер `collapsed`) → `notify::collapsed` → наш колбэк →
  `cc_overview_get_header`. В GIR — `return-value transfer-ownership="none"`
  (`/usr/share/gir-1.0/Adw-1.gir`, `adw_navigation_page_new`).
- Патч `12-overview-lifecycle.patch` (только `shell/cc-window.c`):
  `g_object_ref_sink()` вокруг `adw_navigation_page_new()`, снятие ссылки
  (`g_clear_object (&self->overview_page)` + `self->overview = NULL`) в
  `cc_window_dispose`, проверка `CC_IS_OVERVIEW` в
  `on_split_view_collapsed_changed_cb`, маркер-трасса
  `Overview page kept alive` для `check.sh`.
- Проверено: `make check-control-center` — **17/17**; под Xvfb ресайз
  1120→520→900→1120 и обратно с открытым «Дисплеем» — в журнале пусто;
  клик по строке «Обзор» возвращает главную (снимок `our15-overview`),
  процесс жив; CSS-ошибок нет.
- **BUILT:** `gnome-control-center 1:48.4-1~deb13u1+our15 2026-12-11`.

### Этап 4 (индекс поиска) — сделано 2026-12-11, пакет `+our16`

- Патч `13-search-index.patch` (253 строки, `shell/cc-panel-list.c`):
  статическая таблица `search_index_items` — ~26 записей «строка → панель»
  (ночной свет, яркость, масштаб, частота обновления, громкость, микрофон,
  «Прослушивать микрофон», профиль питания, автояркость, отключение экрана,
  обои, раскладка, сочетания клавиш, скорость указателя, прокрутка,
  «Не беспокоить», местоположение, камера, приложения по умолчанию, дата и
  время, пользователи, обновления, о системе, крупный текст, экранный чтец).
  Строки добавляются в `search_listbox` при `cc_panel_list_add_panel()`;
  у `RowData` два новых поля — `is_index_item` и `parent_panel_id`.
- Поведение: тот же фильтр «все слова совпали» (название, подпись-панель,
  переведённые keywords), сортировка — категории всегда выше пунктов индекса,
  `search_header_func` рисует заголовок `_(«Settings»)` над первым пунктом;
  активация идёт через существующий `search_row_activated_cb`, который по
  `parent_panel_id` находит строку панели в `main_listbox` и «нажимает» её —
  поэтому переключение вида, подсветка и центрирование строки работают как
  для обычного результата.
- `13-po-ru-search-index.patch` (130 строк): переводы 15 новых названий и всех
  ключевых слов. Попутно из `po/ru.po` удалены два устаревших `#~ msgid`
  («Pointer Speed», «Natural Scrolling»): `msgfmt` в этой версии считает
  их дублями новых записей и падает.
- **Грабли:** `strings` не видит имена функций и статических массивов, поэтому
  маркер проверки — литерал ключевых слов `loopback, mic monitoring, listen`;
  перевод проверяется по `msgunfmt … | grep 'Профиль питания'`.
- Проверено под Xvfb (1120×720): «ноч» → «Дисплей» + «Ночной свет · Дисплей»;
  «обои» → «Внешний вид» + «Обои · Внешний вид»; «ярк» → «Питание» (keyword
  `яркость`), «Яркость · Дисплей», «Автоматическая яркость · Питание». Клик по
  пункту индекса закрывает поиск, открывает панель и подсвечивает её в
  сайдбаре (снимки `search-noch`, `search-oboi`, `search-yark`,
  `after-click-power`). CSS-ошибок и CRITICAL в stderr нет.
- **BUILT:** `gnome-control-center 1:48.4-1~deb13u1+our16 2026-12-11`;
  `make check-control-center` — **19/19**.

**Этап 4 — сделано 2026-12-11, пакет `+our16`.** Индекс конкретных настроек:
таблица «строка → панель» (~26 записей) в `shell/cc-panel-list.c`, строки
показываются в результатах поиска под заголовком «Настройки» и ведут в свою
панель. 51 `.ui` на лету не сканируется — только статический список плюс
существующие `Keywords` панелей. Подробности — раздел «Этап 4 (индекс поиска)»
выше.

### Открытые решения

1. Поиск: постоянно видимое поле на широком окне или текущая лупа-пилюля?
2. Главная: всегда «Обзор» при старте или последняя панель, как сейчас?
3. Плитки быстрого доступа: только переход в панель (рекомендуется) или
   дублирующие переключатели/слайдеры?
4. «Дисплей»: полная перекомпоновка `.ui` или сначала CSS + заголовок/статус?
5. Название/идентичность дизайн-системы: оставляем «Vesper/янтарь» без нового
   имени или вводим имя для слоя Настроек?

### Проверка и откат

- `make check-control-center` (сейчас 21/21; этапы добавляют маркеры).
- Снимки окон — только через XWayland: раздел «Проверка вида на Wayland» выше
  (`GDK_BACKEND=x11 GSK_RENDERER=cairo` + `tools/shot.sh`).
- Обход всех панелей, особенно «Система» → подстраница → «назад»; поиск;
  свёрнутое окно 520×640; отсутствие CSS-ошибок в stderr; Nautilus не задет
  (правила с префиксом `navigation-split-view`).
- Гистограмма: синих `#3281ea/#1a73e8` — 0, янтарь `#ffc799` — есть.
- Откат: `make unhold-control-center && sudo apt install --reinstall
  gnome-control-center`; CSS-блок этапа 1 удаляется/перегенерируется.

### Состояние на 2026-12-11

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

## X-3 — «Питание» как на десктопе (сделано 2026-12-11, пакет `+our17`)

**Запрос:** убрать из Настроек ноутбучные пункты — машина настольная
(`Chassis: desktop`, батареи нет).

**Что выяснилось при чтении кода 48.4 (важно):** батарейные строки
(`Battery Level`, `Battery Charging`, «Показывать заряд в процентах»,
«Автоматическая экономия при низком заряде») **стоковый код уже прячет**:
`up_client_changed()` и `setup_general_section()` смотрят на `has_batteries`
(`devices_have_batteries()` по списку UPower), а `switch_to_single_page_layout()`
сводит панель в одну страницу. На этой машине `upower -e` отдаёт только
`DisplayDevice` — устройств-батарей нет вообще, поэтому патчить было нечего,
план X-3 в этой части оказался устаревшим.

**Что оставалось ноутбучным:** группа «Автоматический режим ожидания» —
это `suspend_on_ac_group`, который на десктопе специально показывается под
заголовком battery-группы (`set_ac_battery_ui_mode()`).

**Сделано:**

1. `gnome-control-center-custom/14-power-desktop.patch` (только
   `panels/power/cc-power-panel.c`): при `!self->has_batteries` группы
   `suspend_on_ac_group`, `suspend_on_battery_group` и `suspend_notice_group`
   не показываются, ветка биндингов `sleep-inactive-*` пропускается;
   `update_suspend_notice_visibility()` в этом режиме всегда прячет подсказку
   (иначе `notify::active` от привязки gsettings показал бы баннер без
   переключателя). Маркер для `check.sh` — `auto-suspend groups hidden`
   (`g_debug`). На машинах с батареей поведение стоковое.
2. `powerprofilesctl set balanced` (был `performance`) и
   `gsettings set org.gnome.settings-daemon.plugins.power
   power-saver-profile-on-low-battery false` — ключ без батареи мёртв,
   но `true` в нём бессмыслен. `idle-dim` уже был `false`.
3. `rebuild.sh` → `OUR=+our17`, `check.sh` — новая проверка (20 проверок, 20/20).

**Проверено** под Xvfb (`Xvfb :99` + `GDK_BACKEND=x11 GSK_RENDERER=cairo
gnome-control-center power`): в «Питании» остались «Режим питания»
(сбалансированный выбран), «Действие кнопки питания», «Автоматическое
выключение экрана» + задержка; автосна нет, CSS-ошибок и CRITICAL в stderr нет,
янтарь на месте. Снимки: `screenshots/2026-12-11-x3-power-before.png` /
`...-after.png`.

## X-8 — тема в Настройках: стекло и прозрачность (сделано 2026-12-11, `+our18`)

**Запрос:** «настройки темы — нужно ли стекло, какая прозрачность и т.д. —
добавить в Настройки», а не только правкой `theme/tokens.toml`.

**Как сделано** (по образцу `micmon`: панель только передаёт значения,
логика — в утилите):

1. `theme/tset.py`, ставится как `~/.local/bin/theme-tset` (имя `tset` занято
   ncurses-утилитой из `/usr/bin`, поэтому `-tset`). Команды: `get`,
   `glass on|off`, `set window|terminal|panel <процент>`. Правит **только**
   секцию `[alpha]` в `tokens.toml` (заметки и выравнивание сохраняются),
   запускает `gen.py --apply` и `settings.py --apply`; `glass` дополнительно
   переключает `blur` у Blur my Shell (`applications`, `panel`, `dash-to-dock`)
   через `gsettings --schemadir`; при смене панели — переключение
   `user-theme name` туда-обратно, иначе Shell не перечитает CSS.
   Каталог темы ищется по `GNOME_TOOLS_THEME`, рядом со скриптом и в
   `~/x11-tools/theme` — установленный скрипт не зависит от своего места.
2. Патчи `15-appearance-glass.patch` (`.`ui` + `.c`) и
   `15-po-ru-glass.patch`: в «Внешнем виде» после «Акцентного цвета» —
   группа «Тема»: свитч «Стеклянные поверхности» и три ползунка
   (окна, терминал, панель, 50–100 %).
   **Грабли:** `value-changed` у `GtkRange` в GTK4 без аргументов, поэтому в
   `.ui` его не подключить `swapped="yes"` + `object="…"` — обработчик получает
   только `self` и не знает, чей это ползунок; соединение сделано в C
   (`g_signal_connect`), а ползунки живут детьми строки (как в «Дисплее»),
   а не в `suffix`. Ход ползунка склеивается таймером 250 мс.
3. `check.sh` — проверка по строке `theme-tset` в бинарнике (21 проверка).

**Ограничения, известные и записанные в UI-подписи:** GTK4 не перечитывает
`gtk.css` на лету (прозрачность окон — после перезапуска приложения), kitty —
после перезапуска, состояние группы читается при открытии панели.

**Проверено** под Xvfb: `theme-tset get` → 92/94/72; клик по свитчу →
`glass=0`, окна и терминал 100 %, `blur=false`; клики по ползункам пишут
`window=63`, `terminal=63`, `panel=54` в `tokens.toml` и перегенерируют
`gtk.css`; `make theme-check` — 0. Снимок: `screenshots/2026-12-11-x8-theme.png`.


## Где что искать

- Задачи проекта — `task project:gnome-tools list` (Vikunja: `projects sync`);
  файлов-карточек в репозитории нет, план — раздел «GNOME-окружение» выше.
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
  раздел «X-6» выше. Проверка — снимок окна `import -window <id>` и гистограмма:
  синих `#3281ea/#1a73e8` быть не должно, янтарь `#ffc799` — быть.
- X-7 (редизайн «Настроек»): план, токены, этапы и открытые решения — раздел
  «X-7» выше. Новые патчи — `06-header-help`, `07-overview`, `08-display`,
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
  GSK_RENDERER=cairo`, снимается `import`'ом); рецепт — «Проверка вида на Wayland».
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
