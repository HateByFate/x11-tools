# nautilus-settings-window

Полноценное окно настроек Nautilus вместо поповера «⋯» в шапке: постоянный
сайдбар с разделами, как в macOS System Settings, в оформлении нашего окна
файлов (одна общая шапка, сайдбар — плавающая карточка, янтарный выбор).

| Патч | Файлы | Что делает |
| --- | --- | --- |
| `01-preferences-window.patch` | `src/resources/ui/nautilus-preferences-dialog.ui`, `src/nautilus-preferences-dialog.c` | `AdwPreferencesDialog` → `AdwApplicationWindow` + `AdwNavigationSplitView`; страницы в `GtkStack`; в окно переехали сочетания клавиш, действия окна, справка и «О файлах» |
| `02-po-ru-settings.patch` | `po/ru.po` | перевод новых строк окна |
| `03-stack-transition.patch` | `.ui` | `crossfade` 180 мс между разделами |
| `04-stack-non-homogeneous.patch` | `.ui` | `vhomogeneous=false`: прокрутка идёт по содержимому видимого раздела, а не по самому высокому |
| `05-preferences-lifecycle.patch` | `.ui`, `src/nautilus-preferences-dialog.c` | `hide-on-close=True` + проверка `gtk_window_get_child()` перед `gtk_window_present()`: закрытое окно больше не превращается в пустой «зомби» |

Шестерёнку в шапке переделывает `../nautilus-toolbar-layout/07-settings-button.patch`.

## Структура окна

```
AdwApplicationWindow        ← класс nautilus-window (наш радиус/лава)
└─ AdwToastOverlay
   └─ AdwToolbarView
      ├─ top: AdwHeaderBar  ← одна полоса, слева «пилюля» с шестерёнкой
      └─ content: AdwOverlaySplitView
         ├─ sidebar: GtkScrolledWindow.settings-card
         │           └─ GtkListBox.navigation-sidebar.settings-list
         │              (заголовки «Настройки» / «Приложение», 8 разделов)
         └─ content: GtkScrolledWindow
                     └─ GtkStack (crossfade 180 ms)
                        ├─ general      ← старые «Общие» + подписи значков + столбцы списка
                        ├─ behavior     ← пункты контекстного меню
                        ├─ performance  ← поиск/миниатюры/счётчики
                        ├─ datetime     ← формат даты и времени
                        ├─ sidebar      ← наши hidden-places
                        ├─ shortcuts    ← 53 сочетания из help-overlay.ui
                        ├─ actions      ← New Window/Tab, Undo/Redo, Quit
                        └─ about        ← версии, Help, About Files
```

`id` строк (`sort_folders_first_row`, `use_tree_view_row`, `open_action_row`,
`show_create_link_row`, `show_delete_permanently_row`, `search_recursive_row`,
`thumbnails_row`, `count_row`, `date_format_simple_row`/`_button`,
`date_format_detailed_row`/`_button`, `captions_0..2_comborow`) сохранены,
поэтому `nautilus_preferences_dialog_setup()` не меняется. Группу «Столбцы
списка» и её `id` (`column_*_row`) добавляет `../nautilus-list-columns/`.

## Жизненный цикл окна (`hide-on-close`, `05-preferences-lifecycle.patch`)

Окно кэшируется в статической переменной `settings_window` (weak pointer), но
раньше закрытие шло штатным путём GTK: `gtk_window_destroy()` снимал всех
детей, объект при этом оставался жив из-за внешних ссылок, а weak pointer
обнуляется только на finalize. В результате следующий `app.preferences`
попадал в ветку «окно уже есть» и делал `gtk_window_present()` над
уничтоженным окном:

- GTK отказывался его мапить (`A window is shown after it has been destroyed.
  This will leave the window in an inconsistent state.` в журнале);
- X-окно при этом оставалось на экране пустым белым прямоугольником, не
  реагировало ни на мышь, ни на `WM_DELETE_WINDOW` (проверено: соседнее окно
  файлов тем же сообщением закрывалось);
- новое окно не создавалось уже никогда — лечилось только `nautilus -q`.

Теперь в `.ui` у `preferences_window` стоит `hide-on-close=True`: закрытие
(×, Esc, Ctrl+W) прячет окно, объект и поверхность остаются валидными, повторное
открытие — один `gtk_window_present()` без пересборки восьми разделов и ~20
иконок. Плюс страховка в C: перед `gtk_window_present()` проверяется
`gtk_window_get_child() != NULL`; если окно всё-таки уничтожили снаружи
(например, при выходе из приложения), кэш сбрасывается и окно строится заново.

## Почему окно не «прыгает» в размере

Минимальный размер окна складывается из содержимого. У `AdwPreferencesPage`
есть своя прокрутка; её ширина и высота попадают в минимум окна, и при смене
раздела окно менялось (820×600 → 896×676). Поэтому:

- страницы больше не прокручиваются сами (`settings_disable_inner_scrolling`);
- крутит внешний `GtkScrolledWindow` с `propagate-natural-width/height=false`;
- `GtkStack` переключается с `crossfade` 180 мс (`03-stack-transition.patch`);
- `GtkStack` не однороден по высоте (`04-stack-non-homogeneous.patch`): иначе
  он равен самому высокому разделу («Сочетания клавиш», ~3000 px) и короткие
  разделы прокручиваются в пустоту.

Итог: 820×600 постоянно, размер окна при смене раздела не меняется. Сама
смена — `crossfade` 180 мс (`03-stack-transition.patch`).

## Оформление

CSS вшить в приложение нельзя: `~/.config/gtk-4.0/gtk.css` грузится с
приоритетом USER и перебивает CSS приложения независимо от специфичности.
Поэтому правила лежат в `settings.css` и ставятся целью:

```sh
make install-settings-css      # допишет блок в ~/.config/gtk-4.0/gtk.css
```

Откат — удалить блок между `>>> nautilus-settings-window` и
`<<< nautilus-settings-window`.

## Иконки в сайдбаре

Тема `Win11-Menus` (см. `../nautilus-menu-icons`) не содержит
`edit-find-symbolic`, `help-about-symbolic`, `sidebar-show-symbolic`,
`preferences-system-time-symbolic`, а в цепочке `Inherits` нет Adwaita —
иконки будут пустыми. Лечится одной строкой в
`nautilus-menu-icons/theme/index.theme`: `Inherits=FluentFolders,Adwaita,hicolor`
(и `make install-icons-theme`).

## Применение и проверка

`nautilus-custom/rebuild.sh` применяет оба патча сам (маркеры: `settings-card`
в `.ui`, `msgid "Behavior"` в `po/ru.po`).

```sh
make check-nautilus      # в т.ч. окно настроек, шестерёнка, перевод
```

Откат — обычный: `make unhold-nautilus && sudo apt install --reinstall nautilus`.
