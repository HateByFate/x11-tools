# x11-tools — контекст для агента

Проект: `~/x11-tools`, git, лицензия MIT. Небольшие утилиты и патчи для X11-сессии
Debian 13 + GNOME 48.7 / mutter 48.7 (сессия X11, не Wayland). Подробности по каждой
утилите — в `README.md` и в `README.md` внутри каталогов; здесь — то, что нельзя
вывести из кода: состояние системы, принятые решения, критика и план.

## Два разных типа артефактов

1. **Свои C-бинарники:** `midmove/`, `headbat/`, `nautilus-refresh/` — собираются
   `make`, ставятся в `~/.local/bin`. Ничего не патчат.
2. **Патчи чужих пакетов:** всё, что с `nautilus-` в названии. Это не утилиты, а
   **патч-пакетная сборка дистрибутива**: `apt source nautilus` → патчи → `.deb` →
   `dpkg -i`. Требует `sudo` на сборку и установку.

Плюс конфиги без кода: `flameshot/`, `nautilus-templates/`, `nautilus-scripts/`.

## nautilus-custom — главное

`nautilus-custom/rebuild.sh` собирает **одну** сборку Nautilus со всеми правками
(раньше было несколько сборок, они затирали друг друга: у всех один
`/usr/bin/nautilus` и один `nautilus.mo`).

| Патч | Что делает | Файлы |
| --- | --- | --- |
| `../nautilus-places-hide/01-places-hide.patch` (633 строки) | скрываемые места в сайдбаре, подменю с галочками, ключ `hidden-places` в gsettings | `data/org.gnome.nautilus.gschema.xml`, `src/gtk/nautilusgtkplacessidebar.c`, `po/ru.po` |
| `../nautilus-menu-icons/*.patch` (4 шт.) | иконки в контекстном меню и меню пути; заодно убраны «Отправить по эл. почте…» и «Видимые столбцы…» | `meson.build`, `src/resources/ui/nautilus-files-view.ui`, `src/nautilus-pathbar.c` |
| `../nautilus-menu-icons/nautilus-menu-icons.c/.h` | реализация вставки иконок | копируются в `src/` |
| `05-po-ru-labels.patch` (11 строк) | «Отправить в корзину» → «Удалить» | `po/ru.po` |

Порядок и идемпотентность заданы в `rebuild.sh`: он проверяет `place_is_hidden` в
`nautilusgtkplacessidebar.c`, наличие `src/nautilus-menu-icons.c` и строку `_Удалить`
в `po/ru.po`; применённый наполовину исходник считает ошибкой и просит другой `WORKDIR`.

```sh
./nautilus-custom/rebuild.sh           # .deb в $WORK (=/tmp/opencode/nautilus-custom)
./nautilus-custom/rebuild.sh install   # + dpkg -i nautilus_*.deb nautilus-data_*.deb + nautilus -q
make nautilus-custom / make install-nautilus-custom
```

Иконочная тема меню (`Win11-Menus`, Fluent System Icons, MIT) ставится отдельно:
`make install-icons-theme` → `~/.local/share/icons/Win11-Menus`, переключает
`gsettings set org.gnome.desktop.interface icon-theme 'Win11-Menus'`
(откат: `icon-theme FluentFolders`, затем `nautilus -q`).

Старые `nautilus-labels/` и `nautilus-menu/` (патч бинарника и `.mo` на стоковом
Nautilus) для объединённой сборки **не нужны** — оставлены для случая, когда стоит
чистый пакет Debian.

### Проверить, что стоит именно наша сборка

```sh
strings /usr/bin/nautilus | grep -cE 'show-place-|Show in Sidebar'   # >0 — наш
strings /usr/bin/nautilus | grep -c 'view.send-email'                # 0 — пункт убран
msgunfmt /usr/share/locale/ru/LC_MESSAGES/nautilus.mo | grep -A1 '^msgid "Mo_ve to Trash"'   # msgstr "_Удалить"
gsettings get org.gnome.nautilus.preferences hidden-places           # массив URI
```

Откат к стоковому пакету: `sudo apt install --reinstall nautilus` (ключ
`hidden-places` остаётся в dconf, стоковому Nautilus он не мешает).

## Состояние на 2026-12-10 (проверено)

- `nautilus 48.3-2` и `nautilus-data 48.3-2` — **наша сборка уже установлена**:
  проверки `strings` и `msgunfmt` выше проходят, `hidden-places` содержит 7 URI
  (`starred`, `Videos`, `Music`, `Pictures`, `x-network-view`, `Documents`, `recent`).
- `deb-src` включён (trixie, security, updates, backports), `libgtk-4-dev` и
  `libadwaita-1-dev` стоят — сборка возможна без доустановки.
- **`apt-mark showhold` пуст.** Версия нашего пакета совпадает с Debian (`48.3-2`),
  отличить свою сборку по `dpkg -l` нельзя.
- `/tmp/opencode/nautilus-custom` пуст (перезагрузка чистит `/tmp`) — следующая
  сборка потянет `apt source` и полные ~10–20 мин.
- Свободно на `/`: 46 ГБ. GNOME Shell 48.7, `XDG_SESSION_TYPE=x11`.

## Критика: что не так с текущим конвейером

По убыванию важности.

1. **Нет `apt-mark hold`.** Любой `apt upgrade` вернёт стоковый Nautilus и молча
   снесёт все правки. Это главная дыра.
2. **Версия пакета не отличается от Debian.** Собираем `48.3-2` при том же `48.3-2`
   в репозитории: `apt` не видит разницы, а значит не видит и повода обновлять по-
   своему; после `hold` непонятно, что именно стоит. Нужно `48.3-2+our1` в
   `debian/changelog` — плюс-версия новее оригинала и не мешает `apt` считать
   нашу сборку апгрейдом.
3. **`SRC=$WORK/nautilus-48.3` зашит в `rebuild.sh`.** Когда trixie получит 48.4+
   (backports/security), скрипт не найдёт каталог. Нужен поиск `nautilus-*` или
   `dpkg-parsechangelog`.
4. **Сборка в `/tmp`.** После перезагрузки всё заново: `apt source` + полная сборка.
   Лучше `~/.cache/nautilus-custom` (не `/tmp`, не в git).
5. **Нет фиксации «против какой версии собрано».** В git не видно, на какой версии
   Debian проверялись патчи. Дешёвое лечение — файл `nautilus-custom/BUILT`
   (версия + дата) или строка в README.
6. **Проверки живут только в README.** Нет `make check-nautilus`, который прогоняет
   три команды из раздела «Проверить» и возвращает код. Без него легко уехать на
   стоковой сборке и не заметить.
7. **Частичное применение патчей ловится руками.** `patch --forward` при расхождении
   контекста оставляет `*.rej` и правит что смог; идемпотентность проверяется
   только для places и icons, но не для `05-po-ru-labels` и не для отдельных
   файлов внутри `nautilus-menu-icons`. Стоит проверять `*.rej` и падать.
8. **Обновления безопасности для зажатого пакета — вручную.** После `hold` надо
   периодически смотреть `apt list --upgradable` и Debian security tracker, иначе
   в файловом менеджере копится известная уязвимость.
9. **Мёртвый груз:** `nautilus-labels/`, `nautilus-menu/` (для стокового пакета),
   `bin/*-test` в git-игноре — ок, но README про них помнит, а Makefile цели держит.
   Не вредит, но путает: две правки одного и того же двумя способами.

## Что хотим сделать (запрос пользователя)

Цель: довести Nautilus до состояния «конфетка» — внешний вид и поведение менять
по своему вкусу, но **без потери текущего вида и функционала**. Переписывание
файлового менеджера с нуля рассмотрено и отклонено: Nautilus 48 = GVfs (монтирования,
SMB/SFTP/MTP), трекер-поиск, thumbnailers, корзина, архивы, интеграция с
libadwaita/GNOME; свой менеджер на GTK4/Python дал бы похожий вид и ~20–30%
функционала. Форк пакета — единственный путь, дающий 100% совпадение, и он уже есть.

### Шаг A — гигиена (без новых патчей)

1. `debian/changelog`: версия `48.3-2+our1` (в `rebuild.sh` — правка перед сборкой
   или патч `06-debian-version.patch`).
2. `sudo apt-mark hold nautilus nautilus-data libnautilus-extension4`.
3. `rebuild.sh`: `SRC` через поиск `nautilus-*`, `WORK` по умолчанию
   `~/.cache/nautilus-custom`.
4. Проверять `*.rej` после каждой серии `patch` и падать.
5. Цель `make check-nautilus` (три проверки из README, ненулевой код при провале).
6. `nautilus-custom/BUILT` — версия Nautilus + дата сборки, обновляется `rebuild.sh`.

### Шаг B — `06-hide-extensions.patch` (главная фича)

Скрывать расширения в списке/сетке, как в Windows. **Самый рискованный патч из всех**,
потому что имя файла в Nautilus — это и есть отображаемое имя (`g_file_get_display_name`
для локальных файлов = имя на диске).

Что нужно тронуть (файлы **подтвердить по исходнику**, это гипотеза, а не факт):

```sh
grep -rn 'nautilus_file_get_display_name' src/ | head -40
grep -rn 'NAUTILUS_FILE_SORT_BY_DISPLAY_NAME' src/
ls src/ | grep -E 'name-cell|list-view|grid-view|file\.c|rename'
```

| Место | Зачем |
| --- | --- |
| `src/nautilus-file.c` | функция отображения имени (единая точка входа) + `compare_for_sort` по отображаемому имени |
| ячейки списка и сетки (`src/nautilus-name-cell.c` / `*-list-view.c` / `*-grid-view.c`) | чтобы имя рисовалось без хвоста |
| `src/resources/.../rename*.ui` + `nautilus-rename-file-popover.c` | переименование обязано править **полное** имя |
| поиск (`nautilus_file_matches_search_query`) | решить политику: искать по полному имени (тогда `.txt` находится, а обрезанное — нет, и наоборот) |
| диалоги конфликтов копирования | показывать полные имена, иначе «копировать поверх?» без имён бессмысленно |

Новые ключи в `data/org.gnome.nautilus.gschema.xml` (схема `org.gnome.nautilus.preferences`):

- `hide-known-extensions` — `b`, по умолчанию `false`;
- `hide-extensions-list` — `as`, набор известных расширений (`txt`, `pdf`, `png`, …);
- переключатель в «Параметрах» Nautilus.

Решения, которые надо принять до кода:

- **Все расширения или только известные?** «Только известные» безопаснее: `.tar.gz`,
  `.sh`, `.c`, `.deb` остаются видны, а `документ.pdf` → `документ`.
- **Что делать при коллизии:** `a.txt` и папка `a` дадут одинаковое «a». Варианты:
  показывать расширение при совпадении; показывать всегда для папок; не прятать
  ничего в папке с коллизией (§ решается по `GHashTable` имён в каталоге).
- **Многоточие:** `archive.tar.gz` → `archive.tar` (как Windows), а не `archive`.
- **Скрытые файлы:** `.bashrc` расширением не считать (точка первая — не расширение).

### Шаг C — косметика без пересборки

`~/.config/gtk-4.0/gtk.css` — скругления, отступы, плотность строк, шрифт имён,
цвет выделения, ширина сайдбара. Применяется сразу, откат — удалить файл.
Именно это даёт «конфетку» дешевле всего; код не трогаем.

### Roadmap

| # | Задача | Риск | Время |
| --- | --- | --- | --- |
| 0 | `apt-mark hold` + версия `+our1` + `SRC`/`WORK` в `rebuild.sh` | низкий | ~30 мин + сборка |
| 1 | `*.rej`-проверка, `make check-nautilus`, `BUILT` | низкий | ~30 мин |
| 2 | `gtk.css` — вид | нулевой | ~1 ч, итеративно |
| 3 | `06-hide-extensions.patch`: ключи + отрисовка + сортировка | **высокий** | 1–2 дня |
| 4 | переименование, поиск, конфликты, коллизии | **высокий** | 1–2 дня |
| 5 | переключатель в «Параметрах» | средний | 2–3 ч |
| 6 | README, проверки, регресс-тест на следующей версии Nautilus | — | по обновлению |

## Где что искать

- Рабочий исходник после сборки: `/tmp/opencode/nautilus-custom/nautilus-48.3`
  (в перспективе `~/.cache/nautilus-custom/nautilus-*`).
- Патчи Debian лежат в `debian/patches` внутри этого дерева — сначала смотреть, не
  правит ли Debian уже то же место.
- gschema: `data/org.gnome.nautilus.gschema.xml`; после установки —
  `gsettings list-recursively org.gnome.nautilus.preferences`.
- Диалог настроек: `data/nautilus-preferences-dialog.ui` (+ `gtk/nautilus-preferences-*.c`).
- Контекстные меню: `src/resources/ui/nautilus-files-view*.ui`, `nautilus-pathbar.c`.
- Поведение расширений nautilus-python: `python3-nautilus` (`Nautilus.MenuProvider`,
  `ColumnProvider`); **на отображаемое имя влиять не может** — поэтому и патч.
- Логи/диагностика: `nautilus -q` затем запуск из терминала `nautilus` (stderr виден);
  `journalctl --user -b | grep -i nautilus`.
- DConf-дамп настроек Nautilus для откатa: `dconf dump /org/gnome/nautilus/ > nautilus.dconf`.

## Правила работы в этом проекте

- Сначала read-only: `git log/status/diff`, `grep` по исходнику, `strings`, `gsettings get`.
- Любая сборка/установка — после подтверждения: `sudo apt-get build-dep nautilus`,
  `dpkg-buildpackage`, `dpkg -i`, `apt-mark hold`, `nautilus -q`.
- Не удалять `debian/` и не пересоздавать дерево молча: в нём debian-патчи.
- Коммиты — по одной теме, русским сообщением, как в `git log`.
- Не трогать `midmove`/`headbat` без прямой просьбы: они работают и не связаны с Nautilus.
- Всё, что требует Wayland, здесь не работает: сессия X11, но проектировать X11-only
  фичи не надо — Nautilus-патчи в коде GTK и от X11 не зависят.
- Секретов в проекте нет; но `~/.cache/nautilus-custom` и `/tmp/opencode` не коммитить.
