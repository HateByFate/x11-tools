# nautilus-labels

Подпись **«Отправить в корзину»** в контекстном меню GNOME Files → **«Удалить»**.

```
правый клик по файлу ──► Переименовать
                         Копировать
                         Вставить
                         Удалить          ← было «Отправить в корзину»
                         Свойства
```

## Почему только подменой файла

Подпись — это `msgstr` из перевода Nautilus:

```
msgid "Mo_ve to Trash"
msgstr "_Отправить в корзину"
```

Домен переводов (`nautilus`) привязан к `/usr/share/locale` на этапе сборки, поэтому
`LANGUAGE`, `TEXTDOMAINDIR` и прочие переменные не помогают: Nautilus всё равно читает
`/usr/share/locale/ru/LC_MESSAGES/nautilus.mo`. Остаётся подменить сам файл.

`patch.sh` распаковывает `.mo` через `msgunfmt`, меняет `msgstr` у записи
`Mo_ve to Trash` и собирает обратно `msgfmt` (нужен пакет `gettext`).

Важно: `msgid "Move to Trash"` без подчёркивания — это запись окна горячих клавиш
(`msgctxt "shortcut window"`). Там остаётся «Отправить в корзину»: меню и окно
клавиш переводятся разными строками, и мы правим только меню.

Функционально ничего не меняется: файл по-прежнему уезжает в корзину.

## Использование

```sh
sudo ./nautilus-labels/patch.sh            # применить (бэкап → /root/nautilus.mo.orig)
./nautilus-labels/patch.sh --check         # 0 — пропатчено, 1 — нет
sudo ./nautilus-labels/patch.sh --revert   # вернуть оригинал из бэкапа
```

То же через Makefile: `make patch-labels`, `make check-labels`, `make revert-labels`.

Скрипт идемпотентный: если строка уже «_Удалить», он просто выходит. Бэкап создаётся
один раз, только с непропатченного файла. После установки Nautilus перезапускается
(`nautilus -q` от имени пользователя из `sudo`); если не получилось — скрипт скажет
сделать это руками.

## Обновления Nautilus

Обновление пакета `nautilus` кладёт свежий `.mo` и затирает патч. Варианты:

| Вариант | Как | Цена |
| --- | --- | --- |
| A. переприменять (выбран) | `sudo make patch-labels` после обновлений; `--check` подходит для автоматики | надо не забыть |
| B. `dpkg-divert` | `sudo dpkg-divert --local --rename --add /usr/share/locale/ru/LC_MESSAGES/nautilus.mo` | весь перевод Nautilus застынет на текущей версии |
| C. сборка из исходников | правка `po/ru.po` + `apt-mark hold nautilus` | долго, пакет заморожен |

Чтобы не забывать, можно повесить APT-hook — после каждой установки пакетов проверять
и допатчивать (файл создаётся один раз, `sudo` не нужен: hook работает от root):

```sh
sudo tee /etc/apt/apt.conf.d/99nautilus-labels >/dev/null <<'EOF'
DPkg::Post-Invoke { "/home/hatebyfate/x11-tools/nautilus-labels/patch.sh || true"; };
EOF
```

Путь в hook абсолютный и от пользователя (`/home/hatebyfate`), поэтому при переносе
репозитория его надо поправить.

## Откат

```sh
sudo ./nautilus-labels/patch.sh --revert
nautilus -q
```

Если бэкапа нет (например, скрипт запускали на уже пропатченной системе) — поставить
заново `sudo apt install --reinstall nautilus`.

## Что не делает

Не трогает пункт «Отправить по эл. почте…»: он появляется от зарегистрированного
обработчика `mailto:` и убирается только через `[Removed Associations]` в
`~/.config/mimeapps.list`, что ломает `mailto:`-ссылки во всей системе — это отдельное
решение, не часть патча перевода.
