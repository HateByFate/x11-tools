# gnome-tools

> Проект переименован 2026-12-11: `x11-tools` → **gnome-tools** (он давно не про
> один X11). Каталог `~/x11-tools`, GitHub-репозиторий и имя `.deb`-пакета
> остались прежними — пути и upgrade не ломаются.

Небольшие утилиты и патчи для Debian + GNOME/mutter. Каждая утилита —
маленький C-бинарник: midmove зависит только от libX11, headbat грузит
GTK/appindicator через `dlopen` (заголовки не нужны), nautilus-refresh —
бинарник плюс расширение Nautilus на Python.

> **Текущая сессия — Wayland** (с 2026-12-11, GNOME 48.7 + NVIDIA 550).
> На Wayland `midmove` работает патчем mutter (`mutter-custom/`: средняя кнопка
> над kitty двигает окно на уровне compositor), «Обновить» в Nautilus — через
> GAction и от типа сессии не зависит; X11-бинарники этих двух утилит остаются
> запасными. `evshot` сам выходит (хоткей там обрабатывает Shell). Подробно — в
> `AGENTS.md`, раздел «Статус в Wayland». Вернуться на X11:
> `~/debian-assistant/scripts/gdm-session.sh x11`.

## Утилиты

| Утилита | Что делает |
| --- | --- |
| [`midmove`](midmove/) | Двигает окно kitty средней кнопкой мыши: держишь кнопку и ведёшь указатель — окно едет, отпустил — остановилось. Короткий клик остаётся обычной средней кнопкой (вставка). На Wayland — патч mutter [`mutter-custom/`](mutter-custom/); расширение [`midmove/wayland/`](midmove/wayland/) не работает (оставлено как история подхода). |
| [`headbat`](headbat/) | Заряд наушников Logitech G435 в трее GNOME + уведомления о низком заряде. Читает по HID-протоколу донгла; опрос пропускается, пока играет звук (чтение глушит звук на ~0.6 с). |
| [`nautilus-refresh`](nautilus-refresh/) | Пункт «Обновить» в контекстном меню фона GNOME Files (правый клик по пустому месту в папке). Расширение nautilus-python + бинарник, который нажимает Ctrl+R в окне Nautilus. |
| [`micmon`](micmon/) | Прослушивание микрофона: `module-loopback` «вход → выход» одной командой (`on/off/toggle/status`). Вызывается переключателем в Настройках → Звук → Вход. |
| [`evshot`](evshot/) | **Print работает при открытом меню.** Хоткей X меню блокирует (монопольный захват клавиатуры), поэтому evshot читает клавиатуры через evdev и сам запускает `flameshot gui`. Открытое меню попадает в снимок. |

## Конфиги

| Файл | Что делает |
| --- | --- |
| [`flameshot/`](flameshot/) | Готовый `flameshot.ini`: в панели только рисование, стрелка и копирование; без сохранения на диск, подсказок и уведомлений; серая рамка, красная кисть. |
| [`theme/`](theme/) | Единая палитра Vesper: один `tokens.toml` → kitty, GTK4/GTK3, Qt5/Qt6, Firefox. `make theme` пишет конфиги, `make theme-check` сверяет; shell-тему только проверяет. Быстрая правка из GUI — `theme-tset` (`glass on/off`, `set window 88`) и группа «Тема» в Настройках → Внешний вид. |
| [`vesper-blur/`](vesper-blur/) | Расширение Shell: настоящее размытие панели, поповеров, быстрых настроек и dash через публичный `Shell.BlurEffect` (режим BACKGROUND). Ставится `make install-vesper-blur`, проверяется `make check-vesper-blur`. Blur my Shell после этого остаётся только для окон приложений — его разделы Panel/Popup/Dash to Dock/Overview выключаются вручную (см. README). |
| [`nautilus-templates/`](nautilus-templates/) | Шаблоны для встроенного пункта Nautilus «Создать документ» (правый клик по фону папки). Ставятся в `~/Templates`: `make install-templates`. |
| [`nautilus-scripts/`](nautilus-scripts/) | Скрипты для меню Nautilus «Скрипты»: копировать путь, сделать исполняемым, сжать в `.tar.gz`, открыть в редакторе. Ставятся в `~/.local/share/nautilus/scripts`: `make install-scripts`. |
| [`nautilus-custom/`](nautilus-custom/) | **Одна сборка Nautilus со всеми правками сразу**: места в сайдбаре, иконки меню, без «Отправить по эл. почте…»/«Видимые столбцы…», «Отправить в корзину» → «Удалить». Отдельные сборки затирали друг друга: `make nautilus-custom`, `make install-nautilus-custom`. |
| [`nautilus-menu-icons/`](nautilus-menu-icons/) | Иконки в контекстном меню Nautilus: пересборка пакета с патчем, который вставляет иконки в штатные пункты GTK-меню. Заодно убирает «Отправить по эл. почте…» и «Видимые столбцы…» из разметки. Сборка теперь объединённая — `make menu-icons` ведёт в `nautilus-custom`. |
| [`nautilus-places-hide/`](nautilus-places-hide/) | Скрытие мест в сайдбаре Nautilus правым кликом: «Скрыть» и подменю «Показывать в сайдбаре» с галочками; ключ `hidden-places` в настройках. Сборка теперь объединённая — `make places-hide` ведёт в `nautilus-custom`. |
| [`nautilus-toolbar-layout/`](nautilus-toolbar-layout/) | Шапка Nautilus: одна общая полоса на всё окно, стрелки в пилюле, путь по ширине содержимого (до 520 px), поиск-лупа разворачивается в поле справа (клик мимо поля, по пустому месту шапки или сайдбара закрывает поиск), меню-шестерёнка; сайдбар — плавающая карточка. Патчи на `nautilus-window.ui`, `nautilus-toolbar.ui`, `nautilus-view-controls.ui`, `nautilus-window-slot.*`, `nautilus-pathbar.c` и небольшие C-правки. Сборка объединённая — `make nautilus-custom`. |
| [`nautilus-settings-window/`](nautilus-settings-window/) | Окно настроек вместо поповера «⋯»: постоянный сайдбар с разделами (Общие, Поведение, Производительность, Дата и время, Сайдбар, Сочетания клавиш, Действия, О программе) в оформлении нашего окна файлов. Компактное 820×600, без «прыжка» размера. Разделы сменяются плавно — `crossfade` 180 мс (патч 03). Шестерёнку в шапке делает `nautilus-toolbar-layout/07`. CSS — `make install-settings-css`. |
| [`gnome-control-center-custom/`](gnome-control-center-custom/) | **Настройки GNOME**: пункт «Прослушивать микрофон» в панели «Звук» → «Вход» (переключатель вызывает `micmon`), на десктопе без батарей убран автосон, и оформление окна в духе окна настроек Nautilus — одна шапка, секции сайдбара, поиск-пилюля, главная «Обзор», страница «Дисплей», группа «Тема» (стекло и прозрачность через `theme-tset`). `make control-center`, `make install-control-center`, `make check-control-center`. |

## Сборка

Нужны `gcc` и заголовки X11:

```sh
sudo apt install build-essential libx11-dev
```

```sh
make            # собрать всё в bin/
make tests      # дополнительно собрать автотесты
make test       # поднять midmove и прогнать автотесты
make install    # поставить в ~/.local/bin, автозапуск GNOME, шаблоны и скрипты Nautilus
make install-templates  # только шаблоны «Создать документ» (существующие не перезаписывает)
make install-scripts    # только скрипты меню «Скрипты» Nautilus
make places-hide        # пересобрать nautilus со скрываемыми местами в сайдбаре (~5 мин)
make install-places-hide  # собрать, поставить и перезапустить Nautilus
make check-nautilus     # код 0, если в системе стоит наша сборка
make hold-nautilus      # зажать пакет (sudo), чтобы apt upgrade не вернул стоковый
make unhold-nautilus    # снять hold
make control-center     # собрать Настройки GNOME с пунктом «Прослушивать микрофон»
make install-control-center  # собрать, поставить и зажать пакеты (sudo)
make check-control-center    # код 0, если пункт на месте и micmon установлен
make uninstall  # удалить установленное
make clean      # убрать bin/
make release    # собрать stripped-бинарники в release/ и deb-пакет в dist/
make deb        # собрать только deb: dist/x11-tools_<верс>_amd64.deb
```

## Установка

Из релиза (рекомендуется):

```sh
sudo dpkg -i dist/x11-tools_0.1.0_amd64.deb
sudo udevadm control --reload && sudo udevadm trigger
```

Пакет содержит бинарники в `/usr/bin`, автозапуск в `/etc/xdg/autostart`, udev-rule для
доступа к G435 в `/usr/lib/udev/rules.d`. Для доступа к донглу без root по-прежнему нужен
`sudo install -Dm644 headbat/70-headbat.rules /etc/udev/rules.d/70-headbat.rules`.

Из исходников:

```sh
make install
```

Все утилиты умеют версию: `midmove -V` / `headbat -V` / `nautilus-refresh -V`
(или `--version`).

`nautilus-refresh` состоит из двух частей: бинарник `nautilus-refresh` и расширение
Nautilus `nautilus_refresh.py`. Для расширения нужен пакет `python3-nautilus`
(в `make install` он не ставится — только в deb-зависимости):

```sh
sudo apt install python3-nautilus
nautilus -q            # после установки расширения — перезапуск Nautilus
```

## Требования и ограничения

- Только **X11**. В Wayland-сессии (в Debian 13 GNOME по умолчанию работает на Wayland)
  эти приёмы не работают: там нет глобального перехвата кнопок и доступа к чужим окнам.
  Проверить сессию: `echo $XDG_SESSION_TYPE`. Исключение — `midmove`: на Wayland его
  поведение даёт патч mutter (`mutter-custom/`), а не бинарник.
- `midmove` во время работы использует `libXtst.so.6` (пакет `libxtst6`, в Debian стоит
  по умолчанию). Заголовки не нужны — библиотека подключается через `dlopen()`.
- `nautilus-refresh` тоже работает только на X11 и тоже подключает `libXtst.so.6` через
  `dlopen()`. Расширению нужен `python3-nautilus`; без него пункт в меню просто не появится.
  Клавиши нажимаются только окну с `WM_CLASS` Nautilus — чужие приложения не трогаются.
- Всё проверено на Debian 13, GNOME 48.7 / mutter 48.7, kitty 0.41.1.

## Структура

```
x11-tools/                    каталог и репозиторий остались под старым именем
├── Makefile                  сборка и установка всех утилит
├── midmove/                  утилита midmove
│   ├── midmove.c             исходник
│   ├── midmove.desktop.in    шаблон файла автозапуска
│   ├── README.md             подробное описание и принцип работы
│   └── tests/                автотесты (настоящие события мыши через XTest)
├── headbat/                  утилита headbat (заряд G435)
│   ├── headbat.c             демон: HID, трей, уведомления
│   ├── protocol.c/.h         протокол донгла и кривая процентов
│   ├── 70-headbat.rules      udev-rule для доступа к донглу
│   ├── headbat.desktop.in    шаблон автозапуска
│   ├── icons/                иконка наушников
│   ├── README.md             описание и протокол
│   └── tests/                автотесты протокола
├── flameshot/                конфиг flameshot (утилита не наша, только .ini)
│   ├── flameshot.ini         конфиг пользователя
│   └── README.md             что изменено и как поставить
├── nautilus-refresh/         пункт «Обновить» в меню фона Nautilus
│   ├── nautilus_refresh.c    бинарник: Ctrl+R в окно Nautilus через XTest
│   ├── nautilus_refresh.py   расширение nautilus-python (пункт меню)
│   ├── README.md             описание и принцип работы
│   └── tests/                автотест (фейковое окно с классом Nautilus)
├── micmon/                   прослушивание микрофона (loopback «вход → выход»)
│   ├── micmon.c              утилита на libpulse: on/off/toggle/status
│   └── README.md             как работает, маркер модуля, ограничения
├── gnome-control-center-custom/  Настройки GNOME: прослушивание микрофона и вид
│   ├── 01-mic-monitor.patch  строка в cc-sound-panel.ui/.c
│   ├── 02-po-ru.patch        перевод строк
│   ├── 03…08-*.patch         шапка, секции, поиск, «Обзор», «Дисплей» (X-6/X-7)
│   ├── rebuild.sh            пересборка пакета и установка с hold
│   └── check.sh              проверки после установки
├── mutter-custom/            mutter с midmove внутри (Wayland)
│   ├── 01-kitty-middle-drag.patch           средняя кнопка над kitty двигает окно
│   ├── 02-middle-release-ends-drag.patch    отпускание кнопки завершает drag
│   ├── rebuild.sh            сборка .deb и установка с hold
│   └── check.sh              проверки после установки
├── tools/
│   └── shot.sh               снимок окна на Wayland-сессии (через XWayland) для проверки
├── nautilus-templates/       шаблоны «Создать документ» (ставятся в ~/Templates)
│   ├── Пустой файл           шаблон: пустой файл без расширения
│   ├── Текстовый файл.txt    шаблон: пустой .txt
│   ├── Заметка.md            шаблон: markdown с заголовком
│   ├── Скрипт bash.sh        шаблон: bash-скрипт с shebang
│   └── README.md             как работает «Создать документ» и как добавить своё
├── nautilus-scripts/         скрипты меню «Скрипты» (ставятся в ~/.local/share/nautilus/scripts)
│   ├── Копировать путь       полные пути выделенных файлов в буфер (нужен xclip)
│   ├── Сделать исполняемым   chmod +x для выделенных файлов
│   ├── Сжать в tar.gz        архив рядом с файлами одним пунктом меню
│   ├── Открыть в редакторе   Sublime Text / GNOME Text Editor / по умолчанию
│   └── README.md             переменные окружения, свои горячие клавиши
└── bin/                      результаты сборки (в git не попадает)
```

## Лицензия

MIT, см. [LICENSE](LICENSE).
