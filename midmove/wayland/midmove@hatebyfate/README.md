# midmove на Wayland (расширение GNOME Shell)

> **Не работает — оставлено как история подхода (2026-12-11).** Событие над
> Wayland-клиентом mutter отдаёт клиенту своим фильтром Clutter и возвращает
> `STOP`, поэтому до `global.stage` и сигнала `captured-event` оно не доезжает.
> Рабочий вариант — патч mutter: [`../../mutter-custom/`](../../mutter-custom/).
> Ниже — как это задумывалось.

То же поведение, что у X11-бинарника [`../midmove.c`](../midmove.c): голое
нажатие средней кнопкой на окне kitty и перетаскивание двигает окно. Разница —
делает это compositor, а не XTest.

## Почему не бинарник

На Wayland:

- нет пассивных захватов `Button2` (XGrabButton) — приложение не может
  «подсмотреть» чужую кнопку;
- нет `XTest` — нельзя синтезировать нажатия;
- нет `_NET_WM_MOVERESIZE` в том виде, в каком его понимает mutter под X11.

Единственный уровень, где это доступно, — расширение Shell: оно живёт внутри
compositor и видит события до того, как они уйдут клиенту.

## Как работает

1. `global.stage` → `captured-event`: голое нажатие средней кнопки (без
   Shift/Ctrl/Alt/Super) над окном с `WM_CLASS = kitty` перехватывается —
   приложение его не получает.
2. Сдвиг указателя больше 3 px — `Meta.Window.begin_grab_op(Meta.GrabOp.MOVING, …)`.
   Дальше окно двигает mutter: прилипание к краям, тайлинг, перетаскивание
   на другой монитор работают как при drag за заголовок.
3. Отпускание средней кнопки мутер обрабатывает сам: для `MOVING` в
   `meta-window-drag.c` срабатывает `button == meta_prefs_get_mouse_button_resize()`,
   по умолчанию это 2 (middle).
4. Если движения не было — клик «переигрывается» через
   `Clutter.VirtualInputDevice` (синтетические press/release средней кнопки на
   том же месте). В kitty остаётся вставка средней кнопкой, как раньше.

**Грабли (проверено):** `global.stage.get_actor_at_pos(PickMode.REACTIVE, …)`
на Wayland возвращает не `Meta.WindowActor`, а дочерний surface-актор — либо
саму сцену. Проверка `picked instanceof Meta.WindowActor` поэтому всегда давала
«интерфейс Shell» и нажатие уходило в kitty (вставка работала, окно не ехало).
Окно теперь ищется по цепочке предков, а интерфейсом Shell считается только
актор, который не сцена и не содержит окна.

## Установка

```sh
make install-midmove-wayland     # копирует в ~/.local/share/gnome-shell/extensions и включает
```

Откат:

```sh
gnome-extensions disable midmove@hatebyfate
make uninstall-midmove-wayland
```

Расширение включается/выключается без перезапуска сессии; на X11 оно не
загружается (в `metadata.json` только shell 48), поэтому автозапуск
`midmove`-бинарника ему не мешает.

## Отладка

**Код расширения кэшируется на всю сессию.** `extensionSystem.js` в Shell 48
грузит модуль через `await import(extensionJs.get_uri())` без cache-busting,
поэтому `gnome-extensions disable/enable` выполняет уже загруженный код:
«A different version was loaded previously. You need to log out for changes
to take effect». Правка `extension.js` начинает действовать только после
перезахода в сессию.

Поэтому отладка включается не правкой кода, а файлом-флагом; он проверяется на
каждой записи, перезаход не нужен:

```sh
touch $XDG_RUNTIME_DIR/midmove-debug      # включить
tail -f  $XDG_RUNTIME_DIR/midmove.log     # смотреть
rm       $XDG_RUNTIME_DIR/midmove-debug   # выключить
```

Пишется: первое полученное нажатие и первое движение (доходят ли события до
расширения вообще), `press 2` с координатами и состоянием модификаторов,
результат `get_actor_at_pos`, окно и его `WM_CLASS`, перехват, `begin_grab_op`
и его возврат, отпускание, переигрывание клика.

## Что проверить руками

1. Средняя кнопка + движение по окну kitty — окно едет, прилипает к краям.
2. Короткий клик средней кнопкой — вставка первичного выделения в kitty.
3. Ctrl/Shift/Alt + средняя кнопка — расширение не вмешивается.
4. Средняя кнопка над другими окнами (Nautilus, Firefox) — не трогаем.
5. Меню Shell (правый клик по панели) — клик не перехватывается.
