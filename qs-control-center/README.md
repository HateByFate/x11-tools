# qs-control-center — быстрые настройки в духе Control Center

Расширение GNOME Shell 48: раскладка меню быстрых настроек (`Super+S` /
правый верхний угол) вместо ровной сетки 2×N — плитки-карточки, высокий
медиа-тайл, круглые кнопки без подписей. Часть проекта `x11-tools`.

## Зачем своё расширение

Стоковая сетка QS (`js/ui/quickSettings.js`, класс `QuickSettingsLayout`)
даёт только `column-span`: колонки равные, `row-span` нет, а медиаплеера в
меню GNOME 48 нет вовсе (`mpris.js` — только D-Bus-прокси для клавиш).
Поэтому «высокая» плитка, медиа-тайл и произвольная раскладка CSS-ом не
делаются — нужен свой layout manager и свой виджет.

Код GNOME Shell (GPL) не копируется: расширение живёт на публичном API
`St` / `Clutter` / `Gio` и переиспользует экспортируемые классы
`resource:///org/gnome/shell/ui/quickSettings.js`.

## Установка

```sh
make install-qs     # копирует каталог в ~/.local/share/gnome-shell/extensions
make check-qs       # проверки: файлы, enabled, shell-version, журнал
make uninstall-qs   # откат
```

Каталог расширения: `~/.local/share/gnome-shell/extensions/qs-control-center@hatebyfate`.

**Первая установка** (новый uuid) требует перезахода в сессию: GNOME 48
сканирует каталог расширений только при старте Shell, `Alt+F2 r` в 48 нет, а
`gnome-shell --replace` в systemd-сессии роняет юнит Shell — срабатывает
`org.gnome.Shell-disable-extensions.service`, который выключает **все**
пользовательские расширения (`disable-user-extensions=true`) и показывает
аварийный экран. Не пользоваться.

Дальше правки `app.js` / `layout.js` применяются без перезахода:

```sh
gnome-extensions disable qs-control-center@hatebyfate
gnome-extensions enable  qs-control-center@hatebyfate
```

`extension.js` — тонкий загрузчик: он импортирует `app.js?v=<время>`, потому
что GJS кэширует ESM-модули на процесс и обычный disable/enable запускал бы
старый код. Меняется только загрузчик (редко) — тогда нужен перезаход.

`stylesheet.css` перечитывается вместе с расширением; стили общей темы
(янтарь, стекло, кружки значков) приходят из `kitty-glass-shell` и здесь
не дублируются.

## Этапы

| Этап | Что | Состояние |
| --- | --- | --- |
| A | скелет: `metadata.json`, `extension.js`, `stylesheet.css`, цели `make install-qs/check-qs/uninstall-qs` | сделано |
| B | свой layout manager с `row-span` (`layout.js`), раскладка по видам плиток (`app.js`), загрузчик с cache-busting | сделано, ждёт визуальной проверки |
| C1 | медиа-тайл MPRIS (`media.js`): обложка, трек, исполнитель, кнопки | сделано, ждёт визуальной проверки |
| C2 | «Не беспокоить» и пилюля «Настройки» по макету CC | — |

## Медиа-тайл (этап C)

Плитка 2 колонки × 2 ряда встаёт третьей, после «Сети» и «Bluetooth»
(`app.js`: `ORDER`, `FULL_WIDTH`, `ROW_SPAN.media = 2`).

**Данные.** Никакого своего D-Bus: источник — штатный `MprisSource` из
`resource:///org/gnome/shell/ui/mpris.js` (GNOME Shell 48), один экземпляр на
включение расширения. `app.js` слушает `player-added` / `player-removed`
(они приходят по `CanPlay` плеера, а не только при появлении на шине),
показывает играющего игрока, иначе первого из известных. Активный игрок
пересчитывается и по `changed` любого известного плеера: если один встал на
паузу, а другой заиграл, тайл перепривязывается (смена только трека/обложки
тайл обновляет сам, без перепривязки). `media.js` — только виджет:
подписывается на `changed` у выбранного `MprisPlayer` и перерисовывает
название (`trackTitle`), исполнителей (`trackArtists`),
обложку (`trackCoverUrl`), значок play/pause (`status`) и доступность
«вперёд/назад» (`canGoNext` / `canGoPrevious`).

Нет игрока — тайла нет вовсе (не пустая плашка): `_destroyMediaTile()`
убирает ребёнка из сетки и вызывает `_arrange()`, раскладка схлопывается.
`disable()` отписывается от источника, уничтожает тайл и обнуляет список
игроков, поэтому повторный `enable()` начинает с чистого состояния.

**Обложка.** `St.Icon` с `Gio.FileIcon`: St грузит пиксели асинхронно через
свой кэш текстур, Shell не блокируется. Нет `mpris:artUrl`, битая ссылка или
нет gvfs для `http(s)` — остаётся `fallback_icon_name`
(`audio-x-generic-symbolic`).

**Стили.** Палитра в расширении не дублируется: класс `quick-toggle` на тайле
даёт фон, радиус и высоту из темы `kitty-glass-shell`, `quick-toggle-title` /
`-subtitle` — типографику подписей, `message-media-control` — вид кнопок
(включая `:insensitive` для выключенных «вперёд/назад»). В `stylesheet.css`
только геометрия (тайл шириной в две колонки, размер обложки и кнопок,
отступы `spacing` — у `St.BoxLayout` в 48 нет JS-свойства `spacing`) и один
цвет — янтарный значок play/pause (Vesper `#ffc799` из `theme/tokens.toml`
`[base].accent`; `-st-accent-color` дал бы системный акцент, отдельного токена
медиа-плитки в `@theme:shell-*` пока нет).

**Проверка.**

```sh
make -C ~/x11-tools install-qs && make -C ~/x11-tools check-qs
gnome-extensions disable qs-control-center@hatebyfate
gnome-extensions enable  qs-control-center@hatebyfate
journalctl --user -b -o cat | grep -i 'qs-control-center'
```

В журнале после включения expected-строки: `media ready`, затем `arrange …`
с `media(?)` в списке, если играет плеер (проверить `playerctl`-совместимым
клиентом: Firefox, Telegram, mpv). С `make check-qs` в журнале не должно быть
`media.js не загрузился`.

**Откат медиа-тайла** — без правки кода: убрать `media.js` из установленного
каталога и переключить расширение (`app.js` терпит отсутствие модуля и
пишет предупреждение в журнал, раскладка QS остаётся). Полный откат —
`make uninstall-qs`.

## Раскладка: вид плитки и ширина

Вид плитки (`_classify`) считается на **каждом** `_arrange()`: значок у
переключателя появляется уже после первого прохода (сразу после `enable()`),
поэтому хранить вид в кэше на элементе между проходами нельзя — иначе плитка
навсегда остаётся `other` и уезжает в конец сетки. Появление или смена значка
(`notify::icon-name`) планирует новый `_arrange()` через idle, но только если
от значка действительно меняется вид плитки: у слайдеров громкости значок
меняется на каждый шаг, а вид остаётся прежним. Добавление и удаление детей
сетки (`child-added` / `child-removed`) тоже планируют пересборку; ушедшая
плитка заодно теряет подписку на значок (`_watchIcons` чистит `_iconSignals`).

Полная ширина (2 колонки) — `FULL_WIDTH` в `app.js`: `media` (ещё и 2 ряда,
`ROW_SPAN`), `power`, `volume-out`, `volume-in`, `brightness`, `system`, `dnd`.
`power` — потому что у «Режима питания» двухстрочная подпись («Режим питания» +
профиль в подзаголовке), а в одну колонку она обрезается. Плитки, которых нет в
`ORDER`, — `other` (внешние индикаторы appindicator и расширений): идут в конце
сетки в порядке добавления, в одну колонку.

## Проверка вручную

```sh
gnome-extensions list --enabled | grep qs-control-center
journalctl --user -b -o cat | grep -i 'qs-control-center'
# меню: Super+S, снимок только поповера
import -window root /tmp/opencode/qs.png
```

## Файлы

- `metadata.json` — uuid `qs-control-center@hatebyfate`, `shell-version` 48.
- `extension.js` — загрузчик: импортирует `app.js` с меткой времени (cache-busting).
- `app.js` — раскладка QS, виды плиток, медиа-источник (`MprisSource`) и его teardown.
- `layout.js` — свой layout manager сетки с `row-span`.
- `media.js` — медиа-тайл `CcMediaTile` (обложка, трек, кнопки MPRIS).
- `stylesheet.css` — стили раскладки и медиа-тайла (не тема).
- `check.sh` — автотест, вызывается `make check-qs`.
