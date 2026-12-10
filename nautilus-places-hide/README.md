# nautilus-places-hide

Правый клик по пункту сайдбара GNOME Files (Nautilus) → **«Скрыть»**: место
исчезает из списка. Вернуть — пункт **«Показать скрытые пункты»** в том же меню
любого места. Домашняя папка не скрывается: с неё всегда можно вернуть остальное.

```
правый клик по «Сеть» ──► «Скрыть» ──► пункта больше нет
правый клик по любому месту ──► «Показать скрытые пункты» ──► всё вернулось
```

## Почему патч, а не настройка

Список мест собирается в коде: `src/gtk/nautilusgtkplacessidebar.c`,
`update_places()` вызывает `add_place()` для Home, Recent, Starred, Desktop,
Network, Trash, закладок и томов. У `org.gnome.nautilus.preferences` нет ключей
для «Недавние/Избранные/Сеть/Корзина», а API расширений (`Nautilus.MenuProvider`)
даёт пункты только в меню файлов и фона — до сайдбара не достаёт. Поэтому:

- в схему настроек добавлен ключ `hidden-places` (`as`, массив URI, по умолчанию
  пустой) — состояние хранится в dconf, живёт между запусками;
- `add_place()` не создаёт строку, если URI места в этом списке;
- в контекстное меню строки добавлены две акции: `row.hide` и `row.unhide-all`.

## Что меняется в исходнике

| Файл | Что |
| --- | --- |
| `data/org.gnome.nautilus.gschema.xml` | ключ `hidden-places` в схеме `org.gnome.nautilus.preferences` |
| `src/gtk/nautilusgtkplacessidebar.c` | хелперы `place_is_hidden()` / `set_place_hidden()` / `hidden_places_count()` / `place_can_be_hidden()`, фильтр в `add_place()`, акции и пункты меню, подписка на `changed::hidden-places` |
| `po/ru.po` | перевод двух новых пунктов (иначе в русском интерфейсе они английские) |

Пункты меню спрятаны через `hidden-when=action-disabled`: «Скрыть» недоступно
для закладок (у них есть штатное «Убрать из закладок») и домашней папки,
«Показать скрытые пункты» — когда скрытых нет.

Сайдбар подписан на `changed::hidden-places`, поэтому `gsettings set` применяется
сразу, без перезапуска Nautilus (сам пункт меню — тоже, он вызывает
`update_places()` напрямую).

## Сборка

```sh
sudo apt-get build-dep nautilus      # один раз (ставит ~150 сборочных пакетов)
sudo apt-get install gtk-doc-tools   # debian/rules собирает с -Ddocs=true
./rebuild.sh                         # .deb в /tmp/opencode/nautilus-places-hide
./rebuild.sh install                 # поставить + перезапустить Nautilus
```

Проверить, что патч на месте:

```sh
gsettings list-keys org.gnome.nautilus.preferences | grep hidden   # hidden-places
strings /usr/bin/nautilus | grep "Show _Hidden Places"             # пункт меню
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
