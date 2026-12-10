# nautilus-menu

> **Для нашей сборки не нужен.** В `nautilus-menu-icons/` Nautilus пересобирается,
> и эти пункты удалены прямо из разметки (`04-ui-remove-items.patch`). Этот патч
> остаётся для стокового Nautilus: проверено, что переименование действия пункт
> не скрывает — GTK скрывает его только при `hidden-when`, если действия нет
> совсем (а переименованное имя всё равно находится).

Убирает из GNOME Files лишние пункты меню:

| Пункт | Где виден | Что делаем |
| --- | --- | --- |
| «Отправить по эл. почте…» | правый клик по файлу | скрываем |
| «Видимые столбцы…» | выпадающее меню кнопки вида и правый клик по фону папки (в списке) | скрываем |

Остальное не меняется: Thunderbird и `mailto:`-ссылки работают, «Открыть
с помощью», сортировка, скрытые файлы, зум — как были. Ширина/набор столбцов
в списке по-прежнему меняются мышью за заголовки; пропадает только диалог
`NautilusColumnChooser`.

## Почему не настройкой

Оба пункта описаны в GtkBuilder-разметке, вкомпилированной в `/usr/bin/nautilus`:

```xml
<!-- nautilus-files-view-context-menus.ui, nautilus-view-controls.ui -->
<attribute name="label">Email…</attribute>
<attribute name="action">view.send-email</attribute>
<attribute name="hidden-when">action-disabled</attribute>
```

А «Email…» ещё и включается кодом `src/nautilus-files-view.c` только при
наличии обработчика `mailto:` в системе:

```c
action = g_action_map_lookup_action (view_action_group, "send-email");
g_simple_action_set_enabled (action, mode == NAUTILUS_MODE_BROWSE && app_info_mailto != NULL);
```

Штатных путей два, и оба плохи: отвязать `mailto:` (сломаются все ссылки
`mailto:` в системе, причём `Removed Associations` для схем GIO фактически
игнорирует) или пересобирать пакет (build-deps + `apt-mark hold`).

## Что делает patch.sh

Разметка лежит в ELF-секции `.gresource.nautilus` **без сжатия**, имена
действий встречаются в бинарнике по одному разу каждое. Скрипт меняет их на
несуществующие — ровно та же длина, сдвигов нет:

```
view.send-email       →  view.no-send-ml        (15 байт)
view.visible-columns  →  view.visible-columnz   (19 байт)
```

GTK при `hidden-when="action-disabled"` скрывает пункт, если действие не
найдено (в `gtkmenutrackeritem.c` прямо сказано: «our visibility will be FALSE
forever»). Действий с такими именами в Nautilus нет — пункты пропадают, сам
Nautilus работает как обычно.

Технические детали:

- перед заменой скрипт проверяет состояние каждой пары (есть старое имя / есть
  новое / нет ни того, ни другого); незнакомая сборка → отказ, ничего не ломаем;
- все замены делаются за один проход, новый файл пишется рядом и подменяется
  через `rename(2)` — можно патчить при запущенном Nautilus; режим и владелец
  сохраняются;
- после замены проверяется, что в бинарнике не осталось старых имён, и что
  ресурсы разметки читаются (`gresource extract`);
- бэкап оригинала: `/root/nautilus.bin.orig`.

## Использование

```sh
sudo ./nautilus-menu/patch.sh            # убрать пункты
./nautilus-menu/patch.sh --check         # 0 — всё убрано, 1 — что-то на месте
sudo ./nautilus-menu/patch.sh --revert   # вернуть пункты
```

Через Makefile: `make patch-menu`, `make check-menu`, `make revert-menu`.

Для теста на копии бинарника:

```sh
cp /usr/bin/nautilus /tmp/n.bin
sudo env NAUTILUS_BIN=/tmp/n.bin NAUTILUS_BIN_BAK=/tmp/n.bak SUDO_USER=root \
     ./nautilus-menu/patch.sh
```

## Обновления Nautilus

Обновление пакета кладёт новый `/usr/bin/nautilus`, патч пропадает. APT-hook
переприменяет его вместе с патчем перевода (`nautilus-labels`):

```sh
sudo tee /etc/apt/apt.conf.d/99nautilus-labels >/dev/null <<'EOF'
DPkg::Post-Invoke { "/home/hatebyfate/x11-tools/nautilus-labels/patch.sh >>/var/log/nautilus-labels.log 2>&1 || true"; };
DPkg::Post-Invoke { "/home/hatebyfate/x11-tools/nautilus-menu/patch.sh >>/var/log/nautilus-labels.log 2>&1 || true"; };
EOF
```

Если после обновления разметка изменится (имён не найдётся), скрипт ничего не
сломает: напишет об отказе в лог и выйдет с ошибкой.

## Что стоит знать

- `debsums nautilus` будет ругаться на изменённый файл — это ожидаемо.
- `--revert` возвращает байт в байт (проверено `cmp` с бэкапом); если бэкапа
  нет — `sudo apt install --reinstall nautilus`.
- Пункты скрыты только в меню; сами действия в коде остались, их никто не
  вызывает.
