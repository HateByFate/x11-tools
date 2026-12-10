# nautilus-list-columns

Видимость столбцов списка в окне настроек Nautilus. Пункт «Видимые столбцы…»
из контекстного меню убирает `../nautilus-menu-icons`, поэтому набор столбцов
настраивается в «Основное → Столбцы списка».

| Патч | Файлы | Что делает |
| --- | --- | --- |
| `01-list-columns.patch` | `data/org.gnome.nautilus.gschema.xml`, `src/nautilus-global-preferences.h`, `src/nautilus-list-view.c`, `src/resources/ui/nautilus-preferences-dialog.ui`, `src/nautilus-preferences-dialog.c` | группа «Столбцы списка» с переключателями, ключ `show-star-column` |
| `02-po-ru-columns.patch` | `po/ru.po` | переводы новой группы |

Собирается вместе со всем остальным: `../nautilus-custom/rebuild.sh`.

## Как это устроено

- **Обычные столбцы** (`Size`, `Modified`, `Type`, `Owner`, `Group`,
  `Permissions`, `Detailed Type`, `Accessed`, `Created`, `Recency`).
  Переключатели пишут массив `org.gnome.nautilus.list-view`
  `default-visible-columns`; порядок столбцов не меняется — его задаёт
  `default-column-order`. `name` в массиве есть всегда.
- **«Имя»** не переключается: в этом столбце значок, отступы и стрелка
  разворачивания папок в `use-tree-view`, а ещё он растягивается на свободную
  ширину. Без него список остаётся без дерева и с пустотой справа.
- **«Звезда»** (`Star`) не входит в набор столбцов: `nautilus-list-view.c`
  добавляет её принудительно, если папка внутри home или `starred:///`.
  Поэтому для неё отдельный ключ `show-star-column` (bool, по умолчанию
  `true`); list view слушает `changed::show-star-column` и пересобирает
  видимость сразу, в открытых окнах.
- Столбцы расширений (nautilus-python `ColumnProvider`) в окне не показаны,
  но их записи в `default-visible-columns` не теряются: при сохранении они
  переносятся как есть.
- Per-folder метаданные (`metadata::nautilus-list-view-visible-columns`)
  по-прежнему главнее глобального ключа. Это поведение стока; сейчас таких
  записей нет ни в одной папке, поэтому переключатели действуют везде.

## Проверить

```sh
gsettings get org.gnome.nautilus.list-view default-visible-columns   # массив
gsettings get org.gnome.nautilus.list-view show-star-column          # true/false
gresource list /usr/bin/nautilus | grep preferences-dialog           # .ui на месте
gresource extract /usr/bin/nautilus \
    /org/gnome/nautilus/ui/nautilus-preferences-dialog.ui | grep -c column_star_row
```

## Откат

`git checkout` + пересборка; либо `make unhold-nautilus && sudo apt install
--reinstall nautilus`. Ключ `show-star-column` после отката останется в dconf
и стоковому Nautilus не помешает.
