# nautilus-no-email

Убирает из контекстного меню GNOME Files пункт **«Отправить по эл. почте…»**.

```
правый клик по файлу ──► Копировать
                         Вставить
                         Сжать в архив…
                         Удалить
                         Свойства
```

Остальное не меняется: Thunderbird остаётся, `mailto:`-ссылки в системе
(браузер, письма из других программ) работают как раньше, «Открыть с помощью»
не затрагивается.

## Почему не настройкой

Пункт описан в GtkBuilder-разметке, вкомпилированной в `/usr/bin/nautilus`:

```xml
<item>
  <attribute name="label">Email…</attribute>
  <attribute name="action">view.send-email</attribute>
  <attribute name="hidden-when">action-disabled</attribute>
</item>
```

`src/nautilus-files-view.c` включает действие только при наличии обработчика
`mailto:` в системе:

```c
action = g_action_map_lookup_action (view_action_group, "send-email");
g_simple_action_set_enabled (action,
                             mode == NAUTILUS_MODE_BROWSE &&
                             app_info_mailto != NULL);
```

То есть штатных путей два, и оба плохи:

- отвязать `mailto:` — пункт исчезнет, но сломаются ссылки `mailto:` во всей
  системе (причём `Removed Associations` в `mimeapps.list` GIO для схем
  фактически игнорирует: при снятой ассоциации он всё равно находит
  `org.gnome.Evolution.desktop` из `mimeinfo.cache`);
- пересобрать пакет `nautilus` с патчем разметки — чисто, но нужны
  build-deps и `apt-mark hold`.

## Что делает patch.sh

Разметка лежит в ELF-секции `.gresource.nautilus` **без сжатия**, поэтому
`view.send-email` встречается в бинарнике ровно один раз и её можно заменить
по месту. Скрипт меняет имя действия на несуществующее:

```
view.send-email  →  view.no-send-ml     (ровно 15 байт, сдвигов нет)
```

GTK при `hidden-when="action-disabled"` скрывает пункт, если действие не найдено
(в `gtkmenutrackeritem.c` прямо сказано: «our visibility will be FALSE forever»).
Действия с таким именем в Nautilus нет — пункт пропадает, а сам Nautilus
работает как обычно.

Технические детали замены:

- сначала проверяется, что строка встречается ровно один раз (иначе скрипт
  отказывается — версия сборки другая);
- новый файл пишется рядом и подменяется через `rename(2)`, поэтому можно
  патчить даже при запущенном Nautilus; режим и владелец сохраняются;
- после замены скрипт распаковывает разметку через `gresource extract` и
  проверяет, что там новое имя действия;
- бэкап оригинала: `/root/nautilus.bin.orig`.

## Использование

```sh
sudo ./nautilus-no-email/patch.sh            # убрать пункт
./nautilus-no-email/patch.sh --check         # 0 — убран, 1 — на месте
sudo ./nautilus-no-email/patch.sh --revert   # вернуть
```

Через Makefile: `make patch-no-email`, `make check-no-email`,
`make revert-no-email`.

Для теста на копии бинарника:

```sh
cp /usr/bin/nautilus /tmp/n.bin
sudo env NAUTILUS_BIN=/tmp/n.bin NAUTILUS_BIN_BAK=/tmp/n.bak SUDO_USER=root \
     ./nautilus-no-email/patch.sh --revert
```

## Обновления Nautilus

Обновление пакета кладёт новый `/usr/bin/nautilus`, патч пропадает. Тот же
APT-hook, что и для `nautilus-labels`, переприменяет его автоматически:

```sh
sudo tee /etc/apt/apt.conf.d/99nautilus-labels >/dev/null <<'EOF'
DPkg::Post-Invoke { "/home/hatebyfate/x11-tools/nautilus-labels/patch.sh >>/var/log/nautilus-labels.log 2>&1 || true"; };
DPkg::Post-Invoke { "/home/hatebyfate/x11-tools/nautilus-no-email/patch.sh >>/var/log/nautilus-labels.log 2>&1 || true"; };
EOF
```

Если после обновления разметка изменится (строка найдётся не один раз), скрипт
ничего не сломает: напишет об отказе в лог и выйдет.

## Что стоит знать

- `debsums nautilus` будет ругаться на изменённый файл — это ожидаемо для
  патченного пакета.
- `--revert` возвращает байт в байт (проверяется `cmp` с бэкапом); если бэкапа
  нет, достаточно `sudo apt install --reinstall nautilus`.
- Пункт скрыт только в меню. Само действие `send-email` в коде осталось —
  его никто не вызывает.
