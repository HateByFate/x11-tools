# gnome-control-center-custom

Сборка `gnome-control-center` с пунктом **«Прослушивать микрофон»** в панели
«Звук» → группа «Вход». Переключатель включает и выключает loopback
«микрофон → выход»; сама логика — в утилите
[`micmon`](../micmon/) из этого же проекта.

## Что меняет патч

| Файл | Что делает |
| --- | --- |
| `panels/sound/cc-sound-panel.ui` | в группу `input_group` добавлена строка `AdwSwitchRow` «Listen to _Microphone» с подписью «Play the microphone through the output device» |
| `panels/sound/cc-sound-panel.c` | поле `mic_monitor_row`, привязка из шаблона, вызовы `micmon status/on/off` через `g_spawn_sync`; при открытии панели состояние берётся из `micmon status` (до подписки на `notify::active`, чтобы не включить loopback случайно). Если `micmon` не найден, строка скрыта |
| `po/ru.po` | перевод двух новых строк |

Второй патч — `03-single-topbar.patch` (X-6, внешний вид окна):

| Файл | Что делает |
| --- | --- |
| `shell/cc-window.ui` | окно получает `AdwToolbarView`: одна шапка `AdwHeaderBar` на всё окно — пилюля «Настройки» (иконка + текст, класс `cc-title-pill`), кнопка поиска и меню; ниже `GtkSearchBar`, дальше `AdwNavigationSplitView`. У сайдбара своей шапки больше нет (`GtkScrolledWindow` + `CcPanelList`), `show-title=False`, иначе AdwHeaderBar рисует заголовок окна поверх пилюли |

Шапки панелей (страниц настроек) не трогаются: на подстраницах в них кнопка
«назад». CSS пилюли — в `~/.config/gtk-4.0/gtk.css`, секция 6 (`.cc-title-pill`),
в репозиторий не входит.

Третья пара патчей — `04-panel-sections.patch` и `04-po-ru-sections.patch`
(X-6, сайдбар):

| Файл | Что делает |
| --- | --- |
| `shell/cc-panel-list.c` | `panel_order` переставлен по категориям GNOME; `header_func` вместо `GtkSeparator` ставит `GtkBox.section-heading` + `GtkLabel.heading`; секция считается по предыдущей видимой строке, поэтому скрытые панели (Wi-Fi, планшет) не ломают заголовки |
| `po/ru.po` | «Связь», «Персонализация», «Учётные записи» («Устройства» и «Система» уже были) |

Заголовки: Связь → Устройства → Персонализация → Учётные записи → Система.

Четвёртый патч — `05-search-pill.patch` (X-6, поиск):

| Файл | Что делает |
| --- | --- |
| `shell/cc-window.ui` | `GtkSearchBar` переехал в `AdwHeaderBar` (правая группа): лупа, пилюля с полем (240 px), меню, кнопки окна. Бар обёрнут в `GtkRevealer` — иначе скрытый `GtkSearchBar` резервирует 256 px и лупа уезжает в середину |

Пятый патч — `06-header-help.patch` (X-7, шапка):

| Файл | Что делает |
| --- | --- |
| `shell/cc-window.ui` | «⋯» (`open-menu-symbolic`) → «?» (`help-browser-symbolic`), tooltip «Help» |
| `po/ru.po` | «Справка» |

Меню (горячие клавиши / справка / о программе) остаётся за кнопкой «?».

Шестой патч — `07-overview.patch` (X-7, главная; X-9 этап 3 — по мокапу `overview.png`):

| Файл | Что делает |
| --- | --- |
| `shell/cc-overview.c/.h/.ui` | новый виджет «Обзор»: заголовок с текущей локализованной датой, hero-баннер ОС (векторный пейзаж, «Debian GNU/Linux 13», реальные codename/сеанс, версия GNOME кэшируется один раз, пилюля состояния обновлений), «Рабочая станция» (CPU/GPU/ОЗУ/диск из `/proc/cpuinfo`, DRM/sysfs + `pci.ids`, `/proc/meminfo`, `statvfs`), «Ресурсы» (ЦП/ОЗУ/Диск с полосами; ЦП — разница двух замеров, первый показ «—» и одноразовый таймер 500 мс, без frame clock; `/proc/meminfo`, `statvfs` при показе), «Состояние» (сеть `GNetworkMonitor`, обновления — асинхронная проверка `apt-get -s upgrade` с кэшем 5 мин, при недоступности «Неизвестно»; питание — sysfs без sync D-Bus, при неясном статусе батареи «—») и 5 плиток «Полезные настройки» (Экран, Звук, Сеть, Внешний вид, Пользователи) |
| `shell/cc-window.c/.ui` | «Обзор» — стартовый контент, строка «Обзор» над секциями; панели открываются существующим путём, `last-panel` больше не открывается при старте |
| `shell/cc-panel-list.c/.h` | `cc_panel_list_unselect_all()` — снять подсветку панели при возврате на главную |
| `shell/meson.build`, `gresource.xml.in` | сборка и ресурс нового виджета |

`07-po-ru-overview.patch` добавляет переводы новых строк (включая «Рабочая станция»,
«Полезные настройки», «Состояние системы, ресурсы и быстрые переходы», «Неизвестно»,
«Доступны обновления»). В свёрнутом окне
«Обзор» получает шапку с кнопкой «назад»; в широком она скрыта. Классы `cc-overview-*`,
`cc-useful-tile`, `cc-overview-dot` (+ `-neutral`/`-pending`) оформлены в
`theme/settings.css` (секция 6), цвета — только через токены `tokens.toml`.

Седьмой патч — `08-display.patch` (X-7 этап 3, панель «Дисплей»):

| Файл | Что делает |
| --- | --- |
| `panels/display/cc-display-panel.ui` | страница получила каркас дизайн-системы: `GtkScrolledWindow` → `AdwClamp` (760) → `GtkBox` с заголовком «Дисплеи» (`.cc-page-title`), подзаголовком (`.cc-page-subtitle`) и пилюлей состояния `display_status_chip` (`.cc-pill`). У `displays_titlebar` — `show-title=False`: заголовок живёт в контенте, в шапке остаётся кнопка «назад». Группа одиночного монитора получила заголовок «Monitor» |
| `panels/display/cc-display-panel.c` | `update_page_status_chip()` — «2560 × 1080 · 74,99 Гц» по текущему режиму выбранного (или первого активного) монитора; вызов из `rebuild_ui()` и скрытие пилюли, когда конфига нет или настройки дисплея запрещены |
| `po/ru.po` | подзаголовок страницы и «Monitor» → «Монитор» |

Частота форматируется тем же переводом `"%.2lf Hz"`, что и панель настроек
монитора, поэтому локаль не дублируется в C.

Восьмой патч — `09-display-preview.patch` (X-7 этап 3, шаг B):

| Файл | Что делает |
| --- | --- |
| `panels/display/cc-display-panel.ui` | в карточку «Монитор» (`single_display_settings_group`) первым ребёнком добавлен `GtkBox` `monitor_preview` с классом `cc-monitor-preview` и подписью `monitor_preview_label` |
| `panels/display/cc-display-panel.c` | `update_monitor_preview()` — `GtkAspectFrame` получает пропорцию текущего режима выбранного (или первого активного) монитора, ширину берёт из карточки; подпись «название монитора / 21:9» (`make_aspect_ratio_string`), вызов из `rebuild_ui()` |
| `theme/settings.css` | `.cc-monitor-bezel` — безель с подбородком, `.cc-monitor-screen` — экран с градиентом, `.cc-monitor-led` — янтарный индикатор, `.cc-monitor-preview-label` — подпись; всё из палитры `[settings]` |

Превью — не картинка и не ассет: `GtkAspectFrame` с пропорцией режима
(2560×1080 → 21:9), ширину задаёт карточка, поэтому в узком окне превью
сжимается вместе с ней, а не вылезает за край. Фон и кромку рисует CSS.
В режиме нескольких мониторов карточка «Монитор» живёт на подстранице,
поэтому превью видно только при одном мониторе.

Девятый патч — `10-display-scale.patch` (X-7 этап 3, шаг B, часть 2):

| Файл | Что делает |
| --- | --- |
| `panels/display/cc-display-settings.ui` | строки масштаба (`scale_buttons_row` и `scale_combo_row`) вынесены из общего `listbox` в отдельный `GtkListBox.boxed-list` (`scale_listbox`) — это вторая карточка внутри группы «Монитор», а не строка первой |
| `panels/display/cc-display-settings.c` | `MAX_SCALE_BUTTONS` 5 → 6: у этого монитора шесть поддерживаемых масштабов (100/125/150/175/200/250 %), и сегменты теперь видны; карточка скрывается целиком, когда выбора нет (`num_scales <= 1`), а в свёрнутом окне остаётся прежний combo |

Десятый патч — `11-night-light-dialog.patch` (X-7 этап 3, шаг B, часть 3):

| Файл | Что делает |
| --- | --- |
| `panels/display/cc-display-panel.ui` | подстраница `night-light` заменена на `AdwDialog` (`night_light_dialog`, 560×460, `CcNightLightPage` в `AdwToolbarView`); строка «Ночной свет» больше не делает `navigation.push`, а шлёт `activated` |
| `panels/display/cc-display-panel.c` | привязка `night_light_dialog` и колбэк `on_night_light_row_activated_cb` (`adw_dialog_present`) |

Ночной свет применяется сразу, как и раньше, — в диалоге нет «Отмена/Применить»,
закрывает его × в шапке. `content-height` задан явно: `AdwPreferencesPage`
сообщает натуральную высоту меньше реальной (418 против ~470), и без него
последняя строка «Цветовая температура» обрезалась краем диалога.

Одиннадцатый патч — `12-overview-lifecycle.patch` (исправление X-7 этапа 2):

| Файл | Что делает |
| --- | --- |
| `shell/cc-window.c` | окно держит собственную ссылку на страницу «Обзора» (`g_object_ref_sink`) и снимает её в `dispose`; в колбэке `notify::collapsed` добавлена проверка `CC_IS_OVERVIEW` |

`adw_navigation_page_new()` по GIR отдаёт **плавающую** ссылку (transfer none):
при открытии панели контент сплита меняется, страница уничтожается вместе с
`CcOverview`, и `self->overview` / `self->overview_page` становятся висячими.
Отсюда были `CRITICAL cc_overview_get_header` и `SIGSEGV` в `show_overview`
при сворачивании окна в узкий режим (воспроизведено под Xvfb и подтверждено
backtrace).

Двенадцатый патч — `13-search-index.patch` (X-7 этап 4):

| Файл | Что делает |
| --- | --- |
| `shell/cc-panel-list.c` | статическая таблица `search_index_items` «строка → панель» (~26 записей: ночной свет, яркость, масштаб, частота, профиль питания, громкость, микрофон, обои, раскладка, …); строки добавляются в поисковый список и показываются под категориями с заголовком «Настройки»; клик активирует строку родительской панели |

Индекс статический, 51 `.ui` на лету не сканируется. Строки индекса проходят
через тот же фильтр «все слова совпали» и ту же сортировку (категории всегда
выше), а переход использует существующий `search_row_activated_cb` — через
новое поле `parent_panel_id` у `RowData`. `13-po-ru-search-index.patch` —
перевод новых строк и ключевых слов.

Тринадцатый патч — `14-power-desktop.patch` (X-3, «Питание как на десктопе»):

| Файл | Что делает |
| --- | --- |
| `panels/power/cc-power-panel.c` | когда батарей нет (`has_batteries == FALSE`), группы «Автоматический режим ожидания» (`suspend_on_ac_group`, `suspend_on_battery_group`) и подсказка `suspend_notice_group` не показываются; `update_suspend_notice_visibility()` в этом режиме тоже всегда их прячет |

Батарейные строки (`Battery Level`, `Battery Charging`, «Показывать заряд в
процентах», «Автоматическая экономия при низком заряде») стоковый код скрывает
сам — `up_client_changed()` и `setup_general_section()` проверяют
`has_batteries`. Поэтому патч убирает только оставшийся ноутбучный пункт:
автосон при бездействии. На машинах с батареей поведение не меняется.

Четырнадцатый патч — `15-appearance-glass.patch` (X-8, тема в Настройках):

| Файл | Что делает |
| --- | --- |
| `panels/background/cc-background-panel.ui` | в «Внешнем виде» после «Акцентного цвета» — группа «Тема»: свитч «Стеклянные поверхности», ползунки прозрачности окон, терминала и панели (50–100 %) |
| `panels/background/cc-background-panel.c` | вызовы утилиты `theme-tset` через `g_spawn_sync`: `get` при открытии панели, `glass on/off` и `set <ключ> <процент>` при изменении; ход ползунка склеивается таймером 250 мс, чтобы генератор темы не запускался на каждый пиксель |

Значения живут в `theme/tokens.toml` (`[alpha]`): панель их только передаёт,
вся работа с токенами и генераторами — в `theme/tset.py`
(`~/.local/bin/theme-tset`, имя `tset` занято ncurses-утилитой). Если утилиты
нет, группа скрыта. Состояние читается один раз при открытии панели; GTK не
перечитывает `gtk.css` на лету, поэтому новая прозрачность окон приходит после
перезапуска приложений.

### Патч X-9 этапа 2 — `16-window-sidebar.patch`

Каркас окна и монолитный сайдбар по мокапам `mockups/settings`:

| Файл | Что делает |
| --- | --- |
| `shell/cc-window.ui` | окно 1120×720 (минимум 780×540); шапка 56 px без подложки: шестерёнка + «Настройки» и «?»; сайдбар — три зоны в `GtkBox.cc-sidebar`: закреплённое поле «Поиск настроек», прокручиваемая навигация (`GtkOverlay` + `GtkScrolledWindow.cc-sidebar-nav` с маской краёв), закреплённая кнопка профиля (аватар, имя, «Локальная учётная запись», шеврон) |
| `shell/cc-window.c` | окну добавляется класс `cc-window`; `GtkSearchBar` из шапки убран (`search_entry` живёт в сайдбаре), поиск и Ctrl+F работают как раньше; строка «Обзор» получает класс `cc-overview-active`; профиль берёт имя из `g_get_real_name()` и ведёт в «Пользователи» |
| `shell/cc-panel-list.ui`, `shell/cc-panel-list.c` | строка навигации — индикатор активной полосы 3×15 + иконка/текст, высота 31 px и обрезка длинных названий; заголовки категорий — заглавными; первая видимая строка секции ищется с учётом скрытых панелей (wifi/wacom/wwan); исправлена видимость скрытых панелей в поиске (`visibility != CC_PANEL_HIDDEN`) |
| `po/ru.po` | «Connectivity» → «Подключения», «Local Account» → «Локальная учётная запись» (`16-po-ru-sidebar.patch`) |

Монолитный сайдбар, строки, заголовки категорий, скроллбар 4 px и профиль
оформлены в `theme/settings.css` (секция 3a); фон окна `#101010→#0f0f10` с
тёплым пятном и шапка — секция 1a. Старые классы `cc-title-pill`,
`cc-search-bar`, `section-heading` сохранены в разметке ради проверок и
патчей X-6..X-8.

CSS слоя «Настройки» (`theme/settings.css` → блок `@theme:settings-*` в
`gtk.css`, `make theme`) задаёт типографику, карточки, состояния и классы
`cc-*`. Старые правила секции 6 `gtk.css` пока остаются; карточка сайдбара в
gcc красится не на `GtkListBox` (у списка внутри `GtkViewport` фон в этом окне
не рисуется), а на `viewport`.

Патч применим к **48.4** (Debian 13 trixie, `1:48.4-1~deb13u1`). В 48.4 панель
звука одна: `cc-input-panel`, о котором говорит план X-1, появился только в
GNOME 49, поэтому правится `cc-sound-panel`.

Почему логика вынесена в `micmon`, а не вшита в панель: `g_spawn` двух команд
проще и безопаснее, чем свой `pa_context` внутри системного пакета, а
`micmon` тестируется отдельно от Настроек (`micmon status`, `pactl list short
modules`). Если утилиты нет в `~/.local/bin`, переключатель просто не
показывается. Сама утилита аргументы устройств не передаёт — loopback идёт в
текущий выход по умолчанию и следует за его сменой (см. `../micmon/`).

## Сборка

Требования: `deb-src` (в Debian 13 включён), `micmon` в `~/.local/bin`, один
раз — сборочные зависимости:

```sh
sudo apt-get build-dep -y gnome-control-center   # ~50 пакетов
```

```sh
make -C ~/x11-tools control-center              # .deb в ~/.cache/gnome-control-center-custom
make -C ~/x11-tools install-control-center      # dpkg -i + apt-mark hold
make -C ~/x11-tools check-control-center        # 28 проверок, код 1 при провале
make -C ~/x11-tools theme                       # CSS-слой Настроек (X-7)
```

Или напрямую:

```sh
./rebuild.sh            # собрать
./rebuild.sh install    # собрать, поставить, зафиксировать пакеты
```

`rebuild.sh` ищет исходник в `$WORK` (`~/.cache/gnome-control-center-custom`),
сам делает `apt-get source`, если его нет, переписывает версию в
`debian/changelog` на `+ourN`, применяет патчи (идемпотентно), падает при
`*.rej`, собирает `dpkg-buildpackage -b -uc -us`, пишет `BUILT` (версия и дата).
`WORKDIR=…` задаёт другой каталог.

## Зачем hold

`dpkg -i` сбрасывает фиксацию, поэтому `install` сразу возвращает:

```sh
sudo apt-mark hold gnome-control-center gnome-control-center-data
```

Иначе первый `apt upgrade` вернёт стоковые Настройки и пункт исчезнет.
Обновления безопасности ставить вручную: снять hold, пересобрать на новой
версии, поставить снова.

## Откат

```sh
make -C ~/x11-tools unhold-control-center
sudo apt install --reinstall gnome-control-center
```

Если loopback был включён — сначала `micmon off` (переключатель исчезнет
вместе с патчем, а модуль останется).

## Проверка вручную

```sh
dpkg-query -W -f='${Version}\n' gnome-control-center     # 1:48.4-1~deb13u1+our20
strings /usr/bin/gnome-control-center | grep -c mic_monitor_row
strings /usr/bin/gnome-control-center | grep 'Overview page kept alive'  # фикс «Обзора»
strings /usr/bin/gnome-control-center | grep cc-overview-hero      # «Обзор» X-9 этап 3
strings /usr/bin/gnome-control-center | grep useful_box            # «Полезные настройки»
strings /usr/bin/gnome-control-center | grep display_status_chip   # X-7 этап 3
strings /usr/bin/gnome-control-center | grep monitor_preview       # X-7 этап 3, шаг B
strings /usr/bin/gnome-control-center | grep scale_listbox        # «Масштаб» карточкой
strings /usr/bin/gnome-control-center | grep night_light_dialog   # ночной свет диалогом
strings /usr/bin/gnome-control-center | grep 'loopback, mic monitoring, listen'  # индекс поиска
strings /usr/bin/gnome-control-center | grep cc-sidebar-nav         # каркас/сайдбар X-9 этап 2
strings /usr/bin/gnome-control-center | grep cc-profile-account     # профиль в сайдбаре
msgunfmt /usr/share/locale/ru/LC_MESSAGES/gnome-control-center-2.0.mo \
    | grep -A1 'Listen to _Microphone'
msgunfmt /usr/share/locale/ru/LC_MESSAGES/gnome-control-center-2.0.mo \
    | grep -A1 'Useful settings'
msgunfmt /usr/share/locale/ru/LC_MESSAGES/gnome-control-center-2.0.mo \
    | grep -A1 'Unknown'
apt-mark showhold | grep gnome-control-center
```

Окно: `gnome-control-center sound` → «Вход» → строка «Прослушивать микрофон».
Переключатель → `micmon status` (код 0) → `pactl list short modules | grep loopback`
(модуль с `source_output_name=mic-monitor`) → выключить.

Снимок окна **на Wayland**: Wayland-клиента снять нечем (DBus-скриншот Shell
отвечает «Screenshot is not allowed», портал отдаёт только весь экран), поэтому
окно поднимается через XWayland и снимается `import`'ом:

```sh
GDK_BACKEND=x11 GSK_RENDERER=cairo gnome-control-center display &
../tools/shot.sh Настройки /tmp/opencode/gcc.png
```

`GSK_RENDERER=cairo` обязателен: под XWayland на NVIDIA GL-контекст не
поднимается (`libEGL warning: egl: failed to create dri2 screen`) и окно
исчезает. Подробности — `../tools/shot.sh` и `../docs/HISTORY.md` → «Проверка вида на Wayland».

## Известные мелочи

- В 48.4 домен переводов — `gnome-control-center-2.0.mo` (не
  `gnome-control-center.mo`), это учтено в `check.sh`.
- Панель — часть одного бинарника `/usr/bin/gnome-control-center`; отдельного
  процесса `cc-sound-panel` нет.
- Строка появляется не сразу: Настройки подхватывают новый бинарник при
  следующем открытии, перезапуск сессии не нужен.

## Дальше — X-7

Полный UX/UI-редизайн: главная «Обзор», дизайн-токены, «?» вместо «⋯»,
перекомпоновка «Дисплея» и поиск по конкретным строкам. Сделаны этапы 1–2,
весь этап 3 (шаг A — `06-header-help`, `07-overview`, `08-display`; шаг B —
превью монитора `09-display-preview`, «Масштаб» карточкой `10-display-scale`,
ночной свет диалогом `11-night-light-dialog`) и этап 4 — индекс поиска
`13-search-index`. План, этапы 0–4 и открытые решения —
`../docs/HISTORY.md` → «X-7».
