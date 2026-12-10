# nautilus-places-hide

Правый клик по пункту сайдбара GNOME Files (Nautilus) → **«Скрыть»**: место
исчезает из списка. В том же меню есть подменю **«Показывать в сайдбаре»**:
список всех мест с галочками. Снял галочку — место скрыто, поставил —
вернулось. Домашняя папка не скрывается: с неё всегда можно открыть меню.

```
правый клик по любому месту ──► «Скрыть» ──► пункта больше нет
правый клик по любому месту ──► «Показывать в сайдбаре» ▸ ──► галочки
```

В подменю попадают все встроенные места (Недавние, Избранное, Рабочий стол,
Сеть, Корзина), все закладки и уже скрытые тома/места (их можно включить
обратно, даже если они отключены).

## Почему патч, а не настройка

Список мест собирается в коде: `src/gtk/nautilusgtkplacessidebar.c`,
`update_places()` вызывает `add_place()` для Home, Recent, Starred, Desktop,
Network, Trash, закладок и томов. У `org.gnome.nautilus.preferences` нет ключей
для «Недавние/Избранные/Сеть/Корзина», а API расширений (`Nautilus.MenuProvider`)
даёт пункты только в меню файлов и фона — до сайдбара не достаёт. Поэтому:

- в схему настроек добавлен ключ `hidden-places` (`as`, массив URI, по умолчанию
  пустой) — состояние хранится в dconf, живёт между запусками;
- `add_place()` не создаёт строку, если URI места в этом списке;
- в контекстное меню строки добавлены акция `row.hide` и подменю
  «Показывать в сайдбаре»: каждому месту соответствует stateful-действие
  `row.show-place-N` с boolean-состоянием, по нему GTK рисует настоящую
  галочку. URI действия хранится в `sidebar->place_actions`; действия
  пересоздаются при каждом открытии меню, потому что состав закладок и
  томов меняется.

## Что меняется в исходнике

| Файл | Что |
| --- | --- |
| `data/org.gnome.nautilus.gschema.xml` | ключ `hidden-places` в схеме `org.gnome.nautilus.preferences` |
| `src/gtk/nautilusgtkplacessidebar.c` | хелперы `place_is_hidden()` / `set_place_hidden()` / `place_can_be_hidden()`, фильтр в `add_place()`, акция `hide`, сборка подменю `build_places_submenu()` с stateful-действиями, подписка на `changed::hidden-places` |
| `po/ru.po` | перевод двух новых пунктов (иначе в русском интерфейсе они английские). Перевод пункта «Удалить» — в `nautilus-custom/05-po-ru-labels.patch`, здесь его нет, иначе два патча правят одну строку |

Пункт «Скрыть» недоступен для домашней папки — с неё открывается меню.
Скрывать можно и закладки (вернуть — галочкой в подменю).

Клик по галочке не закрывает меню: `GtkModelButton` на любой клик делает
`gtk_popover_popdown()`, поэтому нажатие перехватывается в capture-фазе,
состояние меняется вручную, а событие до кнопки не доходит. Сопоставление
пункта с URI — по подписи (`GtkModelButton` не отдаёт `action-name`).

Сайдбар подписан на `changed::hidden-places`, поэтому `gsettings set` применяется
сразу, без перезапуска Nautilus (сам пункт меню — тоже, он вызывает
`update_places()` напрямую).

## Сборка

Сборка общая с иконками меню и переводом — см. [`../nautilus-custom/`](../nautilus-custom/),
отдельная установка затирала бы их:

```sh
sudo apt-get build-dep nautilus      # один раз (ставит ~150 сборочных пакетов)
sudo apt-get install gtk-doc-tools   # debian/rules собирает с -Ddocs=true
make -C ~/x11-tools install-nautilus-custom
```

`./rebuild.sh` здесь остался обёрткой над объединённой сборкой.

Проверить, что патч на месте:

```sh
gsettings list-keys org.gnome.nautilus.preferences | grep hidden   # hidden-places
strings /usr/bin/nautilus | grep "Show in Sidebar"              # подменю
```

Управление без мыши:

```sh
gsettings set org.gnome.nautilus.preferences hidden-places "['starred:///', 'network:///']"
gsettings reset org.gnome.nautilus.preferences hidden-places        # показать всё
```

## Откат

```sh
sudo apt install --reinstall nautilus
```

Своё состояние (`hidden-places`) при этом остаётся в dconf и ни на что не влияет.

## После обновления пакета nautilus

Debian перезапишет бинарник стоковым — повторить `./rebuild.sh install`.
Если версия сменится, `apt-get source` подхватит новую, но патч может
потребовать подгонки (контекст `-p1`). Держать пакет от обновлений:
`sudo apt-mark hold nautilus`.
