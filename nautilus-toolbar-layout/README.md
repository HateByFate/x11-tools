# nautilus-toolbar-layout

Четыре патча для Nautilus 48.3. Вместе они делают одну общую шапку на всё
окно и оставляют сайдбар плавающей карточкой под ней.

| Патч | Файлы | Что делает |
| --- | --- | --- |
| `01-toolbar-left.patch` | `src/resources/ui/nautilus-toolbar.ui` | путь и история слева, поиск справа (в стоке путь центрируется `GtkCenterBox`) |
| `02-single-topbar.patch` | `src/resources/ui/nautilus-window.ui`, `nautilus-toolbar.ui` | `NautilusToolbar` поднят над `AdwOverlaySplitView`, у сайдбара убрана своя `AdwHeaderBar`; кнопка «⋯» добавлена в общую шапку |
| `03-app-menu.patch` | `src/nautilus-window.c`, `nautilus-toolbar.c/.h` | модель `app_menu` из шаблона окна передаётся кнопке «⋯», чтобы подписи Undo/Redo продолжали обновляться |
| `04-header-tweaks.patch` | `src/resources/ui/nautilus-toolbar.ui`, `nautilus-view-controls.ui`, `src/nautilus-view-controls.c` | «⋯» → шестерёнка; кнопка режима просмотра без «▾»: `AdwSplitButton` → `GtkButton` с классом `view-toggle`, меню «Параметры отображения» и его модель вырезаны вместе с C-кодом |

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

Настоящее поле поиска (`search_container`, страница `search` того же стека)
живёт в левой группе: при открытом поиске строка ввода появляется после
стрелок, а не по центру. Это осознанно: стек один, и разносить его страницы
по разным группам без правки C нельзя.

## CSS

Раскладка поменялась — позиционные селекторы в `~/.config/gtk-4.0/gtk.css`
должны это учитывать:

- история — `windowhandle box.start > stack button`;
- поиск — `windowhandle box.end > stack button`;
- режим просмотра — `windowhandle box.end .view-toggle` (с патчем 04 вместо `splitbutton`);
- меню приложения (шестерёнка) — `windowhandle box.end > menubutton > button`;
- сайдбар — `.sidebar-pane` и `placessidebar` (карточка).

## Применение

`nautilus-custom/rebuild.sh` применяет патчи сам; идемпотентность:

- 01 — по строке `child type="title"` в `nautilus-toolbar.ui` (после патча её нет);
- 02 — по строке `Search Everywhere` в `nautilus-window.ui` (после патча её нет);
- 03 — по `nautilus_toolbar_set_app_menu` в `nautilus-toolbar.c`.
- 04 — по классу `view-toggle` в `nautilus-view-controls.ui`.

Проверить, что стоит сборка с патчами:

```sh
make check-nautilus                      # в т.ч. app_menu_button в бинарнике
grep -c 'Search Everywhere' ~/.cache/nautilus-custom/nautilus-*/src/resources/ui/nautilus-window.ui   # 0
```

Откат — обычный: `make unhold-nautilus && sudo apt install --reinstall nautilus`.
