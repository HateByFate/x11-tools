# nautilus-toolbar-layout

Патч `01-toolbar-left.patch` правит один файл — `src/resources/ui/nautilus-toolbar.ui`
(Nautilus 48.3). Это не про вид, а про **раскладку** шапки: что где стоит.

## Зачем

В стоке содержимое шапки объявлено как `<child type="title">`, то есть попадает
в `GtkCenterBox`, который центрирует «заголовок». Из-за этого крошки пути висят
по центру окна, а не идут сразу за стрелками истории, как в референсе.
CSS это не лечит: выравнивание решает упаковка, а не стиль.

Что делает патч:

| Было | Стало |
| --- | --- |
| путь (`toolbar_switcher`) — `child type="title"` по центру | `child type="start"` сразу после истории → крошки прижаты влево и сжимаются по содержимому |
| кнопка поиска (`search_button_stack`) — внутри центрируемой группы | `child type="end"` перед переключателем режимов → справа, как в референсе |

Все объекты остались с теми же `id`, поэтому `gtk_widget_class_bind_template_child`
в `nautilus-toolbar.c` продолжает их находить — C-код не менялся.

## Побочный эффект, о котором надо помнить

Настоящее поле поиска (`search_container`, страница `search` того же стека)
теперь тоже живёт в левой группе: при открытом поиске строкa ввода появляется
после стрелок, а не по центру. Это осознанно: стек один, и разносить его
страницы по разным группам без правки C нельзя.

## CSS

Раскладка поменялась — позиционные селекторы в `~/.config/gtk-4.0/gtk.css`
должны это учитывать:

- история — `windowhandle box.start > stack button` (`>` обязателен:
  в `box.start` теперь ещё и `GtkBox#header_toolbar` с крошками);
- поиск — `windowhandle box.end > stack button` (раньше было
  `stack:last-child` — после переноса кнопка поиска уже не последняя).

## Применение

`nautilus-custom/rebuild.sh` применяет патч сам; идемпотентность — по строке
`child type="title"` в `nautilus-toolbar.ui` (после патча её нет).

Проверить, что стоит сборка с патчем, можно по исходнику:

```sh
grep -c 'child type="title"' ~/.cache/nautilus-custom/nautilus-*/src/resources/ui/nautilus-toolbar.ui   # 0
```

Откат — обычный: `make unhold-nautilus && sudo apt install --reinstall nautilus`.
