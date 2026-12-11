# mutter-custom — сборка mutter с утилитой midmove внутри

Патча два: **голая (без модификаторов) средняя кнопка над окном kitty
начинает перемещение окна** — то же поведение, что у X11-бинарника
[`../midmove/`](../midmove/), но на уровне compositor, поэтому работает
и в Wayland-сессии, — и **отпускание средней кнопки это перемещение
завершает**.

## Почему патч, а не расширение Shell

Первая попытка была расширением Shell (`../midmove/wayland/midmove@hatebyfate`).
Она не работает, и вот почему (проверено 2026-12-11 на mutter 48.7):

1. mutter обрабатывает события как **фильтр Clutter**, то есть раньше, чем
   событие дойдёт до актёров сцены (`meta_display_init_events` →
   `clutter_event_add_filter`).
2. В `src/core/events.c` для событий над Wayland-клиентом вызывается
   `meta_wayland_compositor_handle_event()`; она отдаёт нажатие клиенту и
   возвращает `TRUE`, после чего фильтр возвращает `CLUTTER_EVENT_STOP`.
3. `STOP` значит, что до `global.stage` и её сигнала `captured-event`
   событие **не доезжает**. Значит расширение не может ни перехватить
   нажатие, ни запустить `Meta.Window.begin_grab_op` — повода нет.
4. Хитрость: синтетические события (`Clutter.VirtualInputDevice`) до сцены
   доходят, потому что `meta_wayland_seat_handle_event_internal()` отдаёт
   клиенту только события **физических** устройств
   (`event_from_supported_hardware_device` → `CLUTTER_INPUT_MODE_PHYSICAL`).
   На этом легко обмануться при отладке: события в логе есть, а от мыши — нет.

Единственное место, где нажатие ещё можно забрать до клиента, — сама mutter.
Отсюда патч.

## Что делает патч

`01-kitty-middle-drag.patch` — ветка в `meta_window_handle_ungrabbed_event()`
(`src/core/window.c`), рядом с уже существующими «пассивными захватами»
(там же mutter ловит `<Super>+ЛКМ` для перемещения):

```c
if (unmodified && (int) button == 2 && window->has_move_func &&
    meta_window_allows_move (window) &&
    g_strcmp0 (window->res_class, "kitty") == 0)
  {
    if (meta_window_begin_grab_op (window, META_GRAB_OP_MOVING,
                                   clutter_event_get_device (event),
                                   clutter_event_get_event_sequence (event),
                                   time_ms, NULL))
      return CLUTTER_EVENT_STOP;
  }
```

Дальше всё делает штатный `src/compositor/meta-window-drag.c`:

- `META_GRAB_OP_MOVING` двигает окно с прилипанием к краям и тайлингом —
  так же, как перетаскивание за заголовок;
- пока grab активен, события клиенту не идут (`stage_has_grab` в
  `events.c` возвращает `PROPAGATE` до передачи в Wayland), поэтому kitty
  не видит ни движения, ни отпускания;
- отпускание средней кнопки завершает grab: в `meta-window-drag.c` операция
  `MOVING` заканчивается по `button == meta_prefs_get_mouse_button_resize()`,
  а это по умолчанию 2 (средняя).

`02-middle-release-ends-drag.patch` — вторая половина, правка в том же
`src/compositor/meta-window-drag.c`: в условие завершения добавлено
`button == 2`. Без неё при `resize-with-right-button=true` (наш случай,
2026-12-11) `meta_prefs_get_mouse_button_resize()` отдаёт **3**, отпускание
средней не срабатывает, и окно едет за курсором, пока не нажмёшь любую
кнопку (`CLUTTER_BUTTON_PRESS` завершает grab без условий).

Короткий клик средней кнопкой (без движения) патч тоже перехватывает — окно
не двигается, но и вставки в kitty не будет: на Wayland отдать клику
«нажатие+отпускание» обратно нечем (см. пункт 4 выше — виртуальное
устройство клиенту не доставляется). Это осознанная плата за перемещение
окна; кто пользуется вставкой средней кнопкой, может выключить патч
пересборкой без него.

## Сборка и установка

```sh
sudo apt-get build-dep mutter      # один раз, ~50 пакетов
make mutter-custom                 # ~15 минут
make install-mutter-custom         # dpkg -i + apt-mark hold
```

или напрямую:

```sh
./mutter-custom/rebuild.sh            # .deb в ~/.cache/mutter-custom
./mutter-custom/rebuild.sh install    # + установка и hold
```

**Ставится и зажимается четвёрка пакетов** — `libmutter-16-0`,
`mutter-common`, `mutter-common-bin`, `gir1.2-mutter-16`. Все четыре должны
быть одной версии: у `gir1.2-mutter-16` и `mutter-common-bin` в `Depends`
стоит жёсткое `= версия`.

Исходник живёт в `~/.cache/mutter-custom/mutter-<версия>` (переживает
перезагрузку); `WORKDIR=…` задаёт другой каталог. Пересборка без `apt source`
занимает меньше времени.

Установленное видно по версии: `48.7-0+deb13u1+our2` (суффикс дописывает
`rebuild.sh`, он же пишет `BUILT` — версия и дата).

**Проверка:**

```sh
make check-mutter     # 6 проверок, код 1 при провале
```

Вручную:

```sh
dpkg -l libmutter-16-0 | tail -1                       # +our2
strings /usr/lib/x86_64-linux-gnu/libmutter-16.so.0 | grep -x kitty
apt-mark showhold | grep -E 'libmutter-16-0|mutter-common'
```

Изменения вступают в силу после перезагрузки — compositor уже в памяти.

**Откат:**

```sh
make unhold-mutter
sudo apt install --reinstall libmutter-16-0 mutter-common
```

## Что проверить руками

1. Средняя кнопка + движение по окну kitty — окно едет, прилипает к краям.
2. Отпускание средней кнопки — окно остаётся на месте **сразу**, без клика
   (проверять и при `resize-with-right-button=true`).
3. Средняя кнопка над другими окнами (Nautilus, Firefox) — не перехватывается.
4. Ctrl/Shift/Alt + средняя — не перехватывается.
5. Колесо и левая кнопка в kitty — работают как раньше.

## Грабли

- **Ставить только всю четвёрку пакетов одной версии.** 2026-12-11 поставили
  `libmutter-16-0` + `mutter-common` + `mutter-common-bin`, но забыли
  `gir1.2-mutter-16`: стоковый gir требует `libmutter-16-0 (= 48.7-0+deb13u1)`,
  и `apt-get -f install -y` «починил» зависимости, **удалив `gnome-shell`,
  `gdm3`, `gnome-session` и все расширения**. Восстановление:
  `sudo dpkg -i gir1.2-mutter-16_*+our1*.deb` и
  `sudo apt-get install -y --no-remove gnome-shell gnome-session gdm3 gnome-classic gnome-shell-extensions gnome-shell-extension-appindicator gnome-shell-extension-manager gnome-shell-extension-gsconnect nm-connection-editor`.
  Поэтому `rebuild.sh install` ставит все четыре и все четыре держит на hold,
  а `check.sh` сверяет версии.
- Патч привязан к контексту `src/core/window.c` и
  `src/compositor/meta-window-drag.c` версии 48.7. При обновлении
  mutter `patch` упадёт на `*.rej` — это штатно, ветки надо перебазировать
  (в `rebuild.sh` проверка `*.rej` стоит до сборки).
- `mutter` и `mutter-common` на `apt-mark hold`: обновления безопасности
  придут только после снятия hold, пересборки и повторного hold.
- В системе стоит **libmutter-16-0** и **mutter-common**; пакет `mutter`
  (отдельный WM) в GNOME-сессии не нужен и не установлен — его не трогаем.
- Сборка гоняет meson-тесты mutter, а два GL-теста (`cogl-test-offscreen-texture-formats-gl3`,
  `color-state-transform`) падают в Xvfb без GL. `rebuild.sh` поэтому собирает
  с штатным `DEB_BUILD_OPTIONS=nocheck`; если гоняете `dpkg-buildpackage` руками,
  добавьте `nocheck` сами.
