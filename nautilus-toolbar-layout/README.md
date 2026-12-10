# nautilus-toolbar-layout

Десять патчей для Nautilus 48.3. Вместе они делают одну общую шапку на всё
окно, оставляют сайдбар плавающей карточкой под ней, шестерёнка открывает
полноценное окно настроек (см. `../nautilus-settings-window`), а вкладки
переключаются с мягким слайдом.

| Патч | Файлы | Что делает |
| --- | --- | --- |
| `01-toolbar-left.patch` | `src/resources/ui/nautilus-toolbar.ui` | путь и история слева, поиск справа (в стоке путь центрируется `GtkCenterBox`) |
| `02-single-topbar.patch` | `src/resources/ui/nautilus-window.ui`, `nautilus-toolbar.ui` | `NautilusToolbar` поднят над `AdwOverlaySplitView`, у сайдбара убрана своя `AdwHeaderBar`; кнопка «⋯» добавлена в общую шапку |
| `03-app-menu.patch` | `src/nautilus-window.c`, `nautilus-toolbar.c/.h` | модель `app_menu` из шаблона окна передаётся кнопке «⋯», чтобы подписи Undo/Redo продолжали обновляться |
| `04-header-tweaks.patch` | `src/resources/ui/nautilus-toolbar.ui`, `nautilus-view-controls.ui`, `src/nautilus-view-controls.c` | «⋯» → шестерёнка; кнопка режима просмотра без «▾»: `AdwSplitButton` → `GtkButton` с классом `view-toggle`, меню «Параметры отображения» и его модель вырезаны вместе с C-кодом |
| `05-search-pill.patch` | `src/resources/ui/nautilus-toolbar.ui`, `src/nautilus-toolbar.c`, `nautilus-window-slot.c/.h`, `src/nautilus-pathbar.c` | поиск — круглая лупа, при нажатии разворачивается в пилюлю с полем ввода справа (путь на это время убирается); клик мимо поля закрывает поиск; пилюля пути — по ширине содержимого, но не шире 520 px (дальше прокрутка) |
| `06-search-icon.patch` | `src/resources/ui/nautilus-toolbar.ui`, `src/nautilus-query-editor.c` | значок поиска — обычная лупа `system-search-symbolic` вместо «папки с лупой»: и на кнопке, и в префиксе открытого поля |
| `07-settings-button.patch` | `src/resources/ui/nautilus-toolbar.ui`, `src/nautilus-toolbar.c` | шестерёнка перестаёт открывать поповер: `GtkMenuButton` → `GtkButton` с `action-name=app.preferences` и классом `settings-button`; `nautilus_toolbar_set_app_menu()` остаётся пустой, чтобы не менять `nautilus-window.c` |
| `08-tab-switch-animation.patch` | `src/nautilus-window.c`, `src/resources/style.css` | переключение вкладок: новая страница въезжает справа — `opacity` 0.55→1 и `transform: translate(14px)` за 170 мс `ease-out`. Классы `tab-switch-a`/`tab-switch-b` ставит C-код (два класса — чтобы анимация перезапускалась), сама анимация — в `style.css` приложения: в API виджета GTK 4 трансформа нет, а CSS `transform` в 4.18 анимируется |
| `09-search-blank-click.patch` | `src/nautilus-toolbar.c` | клик по пустому месту шапки закрывает поиск: нажатие вне пилюли запоминается, отпускание (если это не перетаскивание окна) вызывает `slot.search-visible = false` |
| `10-sidebar-blank-click.patch` | `src/nautilus-window.c` | клик по пустому месту сайдбара закрывает поиск активного слота: фон карточки фокус не забирает, поэтому focus-leave там не срабатывал |

## Зачем

В стоке шапок **две**: своя у сайдбара (поиск «везде», заголовок, меню) и своя
у содержимого (история, путь, поиск, режимы). Из-за этого окно читается как
две половины, а меню «⋯» висит над сайдбаром.

Патч 01 выравнивает содержимое шапки содержимого. Патч 02 меняет саму
структуру окна:

```
AdwToastOverlay
└─ AdwToolbarView
   ├─ top: NautilusToolbar          ← одна полоса на всё окно
   └─ content: AdwOverlaySplitView
      ├─ sidebar: AdwToolbarView
      │           └─ NautilusGtkPlacesSidebar   ← только карточка, без шапки
      └─ content: AdwToolbarView
                  ├─ AdwTabBar
                  └─ AdwTabView
```

Все `id` (`toolbar`, `split_view`, `places_sidebar`, `progress_indicator`,
`tab_view`, `tab_bar`, `network_address_bar`) сохранены, поэтому
`gtk_widget_class_bind_template_child` в C продолжает их находить.

## Почему C-патч

Модель `app_menu` и секция `undo_redo_section` объявлены в шаблоне окна
(`nautilus-window.ui`), а кнопка «⋯» теперь в шаблоне `NautilusToolbar`.
`menu-model` не резолвится между разными `.ui`, поэтому `03-app-menu.patch`
добавляет `nautilus_toolbar_set_app_menu()` и передаёт модель из
`nautilus_window_init()`. Если просто продублировать меню в `nautilus-toolbar.ui`,
пункты Undo/Redo перестанут менять подписи.

## Побочный эффект, о котором надо помнить

Поиск живёт справа (патч 05): при открытом поиске путь убирается, а лупа
разворачивается в пилюлю с полем ввода. Страница `search` стека
`toolbar_switcher` осталась пустой (`AdwBin`) — C-код переключает её, чтобы
скрыть путь. Клик мимо поля закрывает поиск (focus-leave на
`search_container` → `slot.search-visible = false`), Esc работает как раньше.
Клик по пустому месту шапки закрывает так же (патч 09): `windowhandle` фокус
не забирает, поэтому focus-leave там не срабатывал; жест ловит нажатие вне
пилюли и на отпускании закрывает поиск, перетаскивание окна за шапку кликом
не считается. Клик по пустому месту сайдбара закрывает поиск так же
(патч 10): у `places_sidebar` свой `GtkGestureClick`, строки и так забирают
фокус, поэтому жест нужен только фону карточки.

## CSS

Раскладка поменялась — позиционные селекторы в `~/.config/gtk-4.0/gtk.css`
должны это учитывать:

- история — пилюля на `windowhandle box.start > stack`, кнопки внутри;
- поиск — `windowhandle box.end .search-toggle` (лупа) и `#NautilusQueryEditor` (открытая пилюля);
- режим просмотра — `windowhandle box.end .view-toggle` (с патчем 04 вместо `splitbutton`);
- меню приложения (шестерёнка) — `windowhandle box.end > menubutton > button`;
- путь — `#NautilusPathBar` (ширина по содержимому, максимум 520 px);
- сайдбар — `.sidebar-pane` и `placessidebar` (карточка).

## Применение

`nautilus-custom/rebuild.sh` применяет патчи сам; идемпотентность:

- 01 — по строке `child type="title"` в `nautilus-toolbar.ui` (после патча её нет);
- 02 — по строке `Search Everywhere` в `nautilus-window.ui` (после патча её нет);
- 03 — по `nautilus_toolbar_set_app_menu` в `nautilus-toolbar.c`.
- 04 — по классу `view-toggle` в `nautilus-view-controls.ui`.
- 05 — по `search_area_stack` в `nautilus-toolbar.ui`.
- 06 — по `system-search-symbolic` в `nautilus-toolbar.ui`.
- 08 — по `nautilus-tab-switch-a` в `src/resources/style.css`.
- 09 — по `search_blank_press` в `src/nautilus-toolbar.c`.
- 10 — по `on_sidebar_click_released` в `src/nautilus-window.c`.

Проверить, что стоит сборка с патчами:

```sh
make check-nautilus                      # в т.ч. app_menu_button в бинарнике
grep -c 'Search Everywhere' ~/.cache/nautilus-custom/nautilus-*/src/resources/ui/nautilus-window.ui   # 0
```

Откат — обычный: `make unhold-nautilus && sudo apt install --reinstall nautilus`.
