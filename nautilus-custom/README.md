# nautilus-custom

Одна сборка Nautilus со всеми нашими правками сразу:

| Что | Откуда |
| --- | --- |
| скрываемые места в сайдбаре, подменю с галочками | `../nautilus-places-hide/` |
| иконки в контекстном меню и меню пути | `../nautilus-menu-icons/` |
| без «Отправить по эл. почте…» и «Видимые столбцы…» | `../nautilus-menu-icons/04-ui-remove-items.patch` |
| «Отправить в корзину» → «Удалить» | `05-po-ru-labels.patch` (правка `po/ru.po`) |

Галочки в подменю сайдбара не закрывают меню при клике — можно отметить
несколько пунктов подряд.

## Почему объединено

Каждая из прежних сборок ставила свой `/usr/bin/nautilus` и свой
`nautilus.mo`, поэтому установка одной молча затирала другую. Теперь
пакет один, и правки не конфликтуют.

Бинарные патчи `nautilus-labels` и `nautilus-menu` (правили `/usr/bin/nautilus`
и `nautilus.mo` стокового пакета) удалены: в этой сборке и перевод, и удалённые
пункты меню получаются из исходника, а скрипты оставались вторым способом
делать то же самое.

## Сборка

```sh
sudo apt-get build-dep nautilus      # один раз
sudo apt-get install gtk-doc-tools   # debian/rules собирает с -Ddocs=true
./rebuild.sh                         # .deb в ~/.cache/nautilus-custom
./rebuild.sh install                 # поставить + перезапустить Nautilus
```

Версия пакета получается `48.3-2+our1` (хвост `+our1` дописывается в
`debian/changelog` автоматически): так свою сборку видно в `dpkg -l`, и `apt`
считает её новее дистрибутивной. Каталог исходника определяется по маске
`nautilus-<версия>`, поэтому новая версия в trixie не ломает скрипт.
Другой каталог: `WORKDIR=… ./rebuild.sh`.

Признак частично применённого патча (`*.rej`) — немедленная ошибка сборки:
лучше не собрать, чем поставить полусобранный Nautilus.

Через Makefile: `make nautilus-custom`, `make install-nautilus-custom`.
Старые цели `make menu-icons` и `make places-hide` теперь ведут сюда же.

Иконочная тема для меню ставится отдельно и пересборкой не сносится:
`make install-icons-theme`.

## Проверка и «зажать пакет»

```sh
make check-nautilus        # или ./check.sh: пять проверок, код 1 при провале
make hold-nautilus         # apt-mark hold — иначе apt upgrade вернёт стоковый
make unhold-nautilus       # снять hold (например, перед обновлением)
```

`dpkg -i` сбрасывает у пакетов признак `hold`, поэтому `rebuild.sh install`
сразу выставляет его заново. Если `.deb` ставится вручную — не забыть
`make hold-nautilus`.

`check.sh` проверяет бинарник (`show-place-`, `nautilus_menu_icons_install`,
отсутствие `view.send-email`), перевод в `nautilus.mo` и совпадение версии
установленного пакета с `BUILT` — файлом, который `rebuild.sh` обновляет при
каждой сборке (версия и дата; его стоит коммитить).

Вручную то же самое:

```sh
strings /usr/bin/nautilus | grep -E 'Show in Sidebar|show-place-'
strings /usr/bin/nautilus | grep -c 'view.send-email'      # пункт убран из разметки
msgunfmt /usr/share/locale/ru/LC_MESSAGES/nautilus.mo | grep -A1 'Mo_ve to Trash'
```

## Откат

```sh
make unhold-nautilus            # без этого apt не тронет зафиксированный пакет
sudo apt install --reinstall nautilus nautilus-data libnautilus-extension4
```

dconf-ключ `hidden-places` при этом остаётся и ни на что не влияет.
После обновления пакета `nautilus` сборку надо повторить.
