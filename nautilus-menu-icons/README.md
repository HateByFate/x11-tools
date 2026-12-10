# nautilus-menu-icons

Иконки в контекстном меню GNOME Files (Nautilus 48, GTK 4).

## Почему патч, а не настройка

Меню Nautilus — это `GMenuModel`, который GTK рисует приватными `GtkModelButton`.
Атрибут `icon` GTK принимает, но пункт с текстом иконку прячет жёстко:

```c
/* gtk/gtkmodelbutton.c */
gtk_widget_set_visible (self->image, has_icon && (self->iconic || !has_text));
```

Свойство `iconic` тоже не годится: при нём GTK прячет текст и оставляет только иконку.

## Что делает патч

Не подменяет пункты меню, а вставляет обычный `GtkImage` в уже созданный
штатным GTK `GtkModelButton` (он раскладывает детей обычным box-layout, лишний
ребёнок просто измеряется и рисуется). Поэтому остаются нетронутыми:

- клавиатурная навигация и активация (Enter/Space);
- disabled-состояние (иконка-символика наследует цвет через `currentColor`);
- подменю (поповер подменю — тоже дочерний виджет кнопки, обходим рекурсивно);
- ускорители (`Ctrl+X`, `F2`, `Shift+Ctrl+N`…).

Сопоставление «пункт → иконка» — таблица в `nautilus-menu-icons.c`
(ключ — имя действия `view.*` или id `nautilus-menu-item`; подбор идёт по
атрибуту `action` модели и по тексту пункта, у которого GTK убирает `_`).

Точки подключения: создание попапов контекстного меню и меню пути —
`nautilus-files-view.c` (фон и выделение), `nautilus-pathbar.c` (кнопка папки).

Заодно из разметки удалены два пункта, которые раньше пытались вырезать
правкой строк в бинарнике (`../nautilus-menu/`): «Отправить по эл. почте…» в
меню выделения и «Видимые столбцы…» в меню вида и фона папки. Проверено, что
трюк с переименованием действия их не скрывает: GTK скрывает пункт только при
`hidden-when`, если действия нет *вовсе*, а переименованное имя всё равно
находится (пункт остаётся и просто ничего не делает).

## Файлы

| Файл | Что |
| --- | --- |
| `nautilus-menu-icons.c` / `.h` | новый код: таблица иконок, вставка в `GtkModelButton`, обход подменю |
| `01-meson.patch` | добавляет файлы в `src/meson.build` |
| `02-files-view.patch` | вызов после `gtk_popover_menu_set_menu_model` для меню фона и выделения |
| `03-pathbar.patch` | вызов для меню текущей папки |
| `04-ui-remove-items.patch` | убирает пункты «Отправить по эл. почте…» и «Видимые столбцы…» из разметки |

## Сборка

```sh
sudo apt-get build-dep nautilus      # один раз
sudo apt-get install gtk-doc-tools   # debian/rules собирает с -Ddocs=true
./rebuild.sh                         # .deb в /tmp/opencode/nautilus-icons
./rebuild.sh install                 # поставить
```

Откат: `sudo apt install --reinstall nautilus`.

## После обновления пакета nautilus

Повторить `./rebuild.sh install`. Если Debian обновит версию — свежий
`apt-get source` подхватится автоматически, но патчи могут потребовать
подгонки (контекст `-p1`).

## Ограничения

- Пункты без имени действия внутри «Создать документ» и «Сценарии» получают
  иконку по подменю (`text-x-generic` / `text-x-script`).
- Элементы расширений вне этих подменю (`nautilus-python`: «Обновить»…) пока без
  иконок — у них нет имени действия в таблице.
- Иконки берутся из текущей темы (FluentFolders → Papirus); если имени нет,
  пункт остаётся без иконки.

## Своя тема иконок: Win11-Menus (Fluent)

Патч рисует иконки по именам из таблицы (`edit-cut-symbolic` и т. д.), а сами
картинки берутся из иконочной темы. В `theme/` лежит минимальная тема
`Win11-Menus` с настоящими Fluent System Icons (Microsoft, MIT):

- 29 имён — ровно те, что запрашивает патч (сверено с таблицей в `nautilus-menu-icons.c`);
- наследует `FluentFolders`, поэтому меняются только иконки меню: папки,
  приложения и остальное остаются прежними;
- папки янтарные (`#FFC799`, акцент темы Vesper), консоль синяя, остальное —
  цвет текста. Имена с суффиксом `-symbolic` GTK перекрашивает сам (классы
  `.warning`/`.success`), имена без суффикса (`folder-move`, `folder-copy`,
  `window-new`, `emblem-symbolic-link`) несут цвет прямо в SVG.

Установка / обновление:

```sh
make -C ~/x11-tools install-icons-theme   # копирует тему + переключает gsettings
nautilus -q                               # перечитать тему
```

Пересобрать иконки из исходников Microsoft:

```sh
python3 fetch-fluent-icons.py   # скачать 29 SVG в theme/
python3 colorize.py             # классы палитры + фиксированные цвета
```

Откат на прежние иконки (Papirus через FluentFolders):

```sh
gsettings set org.gnome.desktop.interface icon-theme 'FluentFolders' && nautilus -q
```

Лицензия на иконки — MIT, Microsoft: `theme/LICENSE`.

Если GTK не находит иконку по имени, пункт остаётся без картинки: добавьте имя
в `theme/scalable/actions/` — имя должно совпадать с таблицей в
`nautilus-menu-icons.c`.
