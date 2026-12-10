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

Бинарные патчи `nautilus-labels` и `nautilus-menu` для этой сборки не
нужны: перевод и удаление пунктов уже внутри пакета. Сами скрипты
остаются для стокового Nautilus.

## Сборка

```sh
sudo apt-get build-dep nautilus      # один раз
sudo apt-get install gtk-doc-tools   # debian/rules собирает с -Ddocs=true
./rebuild.sh                         # .deb в /tmp/opencode/nautilus-custom
./rebuild.sh install                 # поставить + перезапустить Nautilus
```

Через Makefile: `make nautilus-custom`, `make install-nautilus-custom`.
Старые цели `make menu-icons` и `make places-hide` теперь ведут сюда же.

Иконочная тема для меню ставится отдельно и пересборкой не сносится:
`make install-icons-theme`.

## Проверка

```sh
strings /usr/bin/nautilus | grep -E 'Show in Sidebar|show-place-'
strings /usr/bin/nautilus | grep -c 'view.send-email'      # пункт убран из разметки
msgunfmt /usr/share/locale/ru/LC_MESSAGES/nautilus.mo | grep -A1 'Mo_ve to Trash'
```

## Откат

```sh
sudo apt install --reinstall nautilus
```

dconf-ключ `hidden-places` при этом остаётся и ни на что не влияет.
После обновления пакета `nautilus` сборку надо повторить.
