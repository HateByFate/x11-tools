// midmove для Wayland — расширение GNOME Shell 48.
//
// Зачем: X11-версия (../midmove.c) пассивно захватывает Button2 и просит
// mutter о _NET_WM_MOVERESIZE; на Wayland ни пассивных захватов, ни XTest нет.
// Это расширение делает то же самое на уровне compositor:
//
//   1. Ловит голую (без Shift/Ctrl/Alt/Super) среднюю кнопку над окном kitty.
//   2. Нажатие перехватывается — приложение его не видит.
//   3. Если указатель сдвинулся больше порога, вызывается
//      Meta.Window.begin_grab_op(MOVING): окно едет как при перетаскивании
//      за заголовок — с прилипанием к краям и тайлингом (всё считает mutter).
//   4. Если движения не было, короткий клик «переигрывается» через
//      Clutter.VirtualInputDevice: в kitty остаётся вставка средней кнопкой,
//      как раньше.
//
// Мутер завершает перемещение по отпусканию средней кнопки: для операции
// MOVING в meta-window-drag.c срабатывает `button == meta_prefs_get_mouse_button_resize()`,
// а это по умолчанию 2 (middle), пока не включён resize-with-right-button.
// Поэтому отпускание средней мы просто пропускаем дальше.
//
// Отладка: код расширения кэшируется на всю сессию (`extensionSystem.js`
// грузит модуль через import() без cache-busting, disable/enable его не
// перечитывает), поэтому отладка включается файлом-флагом, а не правкой кода:
//
//   touch $XDG_RUNTIME_DIR/midmove-debug   → писать $XDG_RUNTIME_DIR/midmove.log
//   rm    $XDG_RUNTIME_DIR/midmove-debug   → молчать
//
// Флаг проверяется на каждой записи, так что перезаход в сессию не нужен.

import Clutter from 'gi://Clutter';
import GLib from 'gi://GLib';
import Meta from 'gi://Meta';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const WM_CLASS = 'kitty';
const THRESHOLD = 3; // px, как DEFAULT_THRESHOLD в midmove.c

const DEBUG_FLAG = GLib.build_filenamev([GLib.get_user_runtime_dir(), 'midmove-debug']);
const LOGFILE = GLib.build_filenamev([GLib.get_user_runtime_dir(), 'midmove.log']);

// Голое нажатие: ни одного «настоящего» модификатора. Кнопки и Lock-маски
// в state тоже приходят, их не трогаем.
const MODIFIERS = Clutter.ModifierType.SHIFT_MASK |
                  Clutter.ModifierType.CONTROL_MASK |
                  Clutter.ModifierType.MOD1_MASK |
                  Clutter.ModifierType.SUPER_MASK;

let logBuf = '';

function log(msg) {
    if (!GLib.file_test(DEBUG_FLAG, GLib.FileTest.EXISTS))
        return;
    const t = GLib.DateTime.new_now_local().format('%H:%M:%S');
    logBuf += `${t} ${msg}\n`;
    if (logBuf.length > 20000)
        logBuf = logBuf.slice(-10000);
    try {
        GLib.file_set_contents(LOGFILE, logBuf);
    } catch (e) {
        // писать некуда — молчим
    }
}

export default class MidmoveExtension extends Extension {
    enable() {
        // Состояние нажатия: {win, x, y, time, device, sequence, dragging}.
        this._press = null;
        this._injecting = false;
        this._vdev = null;
        this._sawPress = false;
        this._sawMotion = false;
        this._handlerId = global.stage.connect(
            'captured-event', (_stage, event) => this._onEvent(event));
        log(`включено (флаг отладки ${DEBUG_FLAG})`);
    }

    disable() {
        if (this._handlerId) {
            global.stage.disconnect(this._handlerId);
            this._handlerId = 0;
        }
        this._destroyVdev();
        this._press = null;
        this._injecting = false;
        log('выключено');
    }

    _onEvent(event) {
        // Свою же инъекцию не перехватываем — иначе получится рекурсия.
        if (this._injecting)
            return Clutter.EVENT_PROPAGATE;

        // Один раз пишем в журнал, что события до расширения вообще доходят.
        if (!this._sawPress && event.type() === Clutter.EventType.BUTTON_PRESS) {
            this._sawPress = true;
            log(`первое нажатие получено, button=${event.get_button()}`);
        }
        if (!this._sawMotion && event.type() === Clutter.EventType.MOTION) {
            this._sawMotion = true;
            log('первое движение получено');
        }

        switch (event.type()) {
        case Clutter.EventType.BUTTON_PRESS:
            return this._onPress(event);
        case Clutter.EventType.MOTION:
            return this._onMotion(event);
        case Clutter.EventType.BUTTON_RELEASE:
            return this._onRelease(event);
        default:
            return Clutter.EVENT_PROPAGATE;
        }
    }

    _onPress(event) {
        if (event.get_button() !== 2)
            return Clutter.EVENT_PROPAGATE;

        const [x, y] = event.get_coords();
        log(`press 2 @${x},${y} state=${event.get_state()}`);
        if (event.get_state() & MODIFIERS) {
            log('зажат модификатор — не вмешиваемся');
            return Clutter.EVENT_PROPAGATE;
        }

        const win = this._windowAt(x, y);
        const cls = win ? win.get_wm_class() : null;
        log(`окно: ${win ? `class=${cls} title=«${win.get_title()}»` : 'нет'}`);
        if (!win || !this._isKitty(win))
            return Clutter.EVENT_PROPAGATE;

        // Нажатие забираем себе: приложению оно не достанется.
        this._press = {
            win,
            x,
            y,
            time: event.get_time(),
            device: event.get_device(),
            sequence: event.get_event_sequence(),
            dragging: false,
        };
        log('нажатие перехвачено');
        return Clutter.EVENT_STOP;
    }

    _onMotion(event) {
        const press = this._press;
        if (!press || press.dragging)
            return Clutter.EVENT_PROPAGATE;

        const [x, y] = event.get_coords();
        if (Math.abs(x - press.x) < THRESHOLD && Math.abs(y - press.y) < THRESHOLD)
            return Clutter.EVENT_STOP;

        press.dragging = true;
        const ok = press.win.begin_grab_op(
            Meta.GrabOp.MOVING, press.device, press.sequence, press.time, null);
        log(`begin_grab_op(MOVING) -> ${ok}`);
        if (!ok) {
            console.error('midmove: begin_grab_op не сработал');
            this._press = null;
            // Нажатие уже проглочено — отдаём клик приложению, чтобы не терять вставку.
            this._replayClick(press);
            return Clutter.EVENT_PROPAGATE;
        }
        // Дальше всё делает мутер: движение и отпускание пропускаем.
        return Clutter.EVENT_PROPAGATE;
    }

    _onRelease(event) {
        const press = this._press;
        if (!press || event.get_button() !== 2)
            return Clutter.EVENT_PROPAGATE;

        this._press = null;
        log(`release 2, dragging=${press.dragging}`);
        if (press.dragging) {
            // Отпускание нужно мутеру — он по нему заканчивает перемещение.
            return Clutter.EVENT_PROPAGATE;
        }

        this._replayClick(press);
        return Clutter.EVENT_PROPAGATE;
    }

    // Короткий клик: синтезируем нажатие и отпускание средней кнопки на том же
    // месте. Событие идёт от отдельного виртуального указателя, поэтому
    // приложение видит обычный клик.
    _replayClick(press) {
        try {
            const seat = Clutter.get_default_backend().get_default_seat();
            if (!this._vdev) {
                this._vdev = seat.create_virtual_device(
                    Clutter.InputDeviceType.POINTER_DEVICE);
            }
            const t = GLib.get_monotonic_time();
            this._injecting = true;
            this._vdev.notify_absolute_motion(t, press.x, press.y);
            this._vdev.notify_button(t, 2, Clutter.ButtonState.PRESSED);
            this._vdev.notify_button(t + 1000, 2, Clutter.ButtonState.RELEASED);
            // Снимаем флаг не сразу: события инъекции доставляются через цикл.
            GLib.idle_add(GLib.PRIORITY_DEFAULT, () => {
                this._injecting = false;
                return GLib.SOURCE_REMOVE;
            });
            log('клик переигран');
        } catch (e) {
            this._injecting = false;
            console.error(`midmove: не удалось переиграть клик: ${e.message}`);
        }
    }

    _destroyVdev() {
        if (!this._vdev)
            return;
        try {
            this._vdev.run_dispose();
        } catch (e) {
            console.error(`midmove: ${e.message}`);
        }
        this._vdev = null;
    }

    // Верхнее окно под указателем. Интерфейс Shell (меню, панель, OSD) всегда
    // выше окон, поэтому сначала спрашиваем у сцены, что лежит под курсором.
    //
    // Важно: get_actor_at_pos() на Wayland возвращает не Meta.WindowActor, а
    // дочерний surface-актор — или саму сцену, если реактивных оконных акторов
    // нет. Поэтому окно ищем по цепочке предков, а «интерфейсом Shell» считаем
    // только актор, который не сцена и не содержит окна.
    _windowAt(x, y) {
        const picked = global.stage.get_actor_at_pos(
            Clutter.PickMode.REACTIVE, x, y);
        log(`pick @${x},${y}: ${picked ? picked.constructor.name : 'null'}`);

        for (let actor = picked; actor; actor = actor.get_parent()) {
            if (actor instanceof Meta.WindowActor)
                return actor.meta_window;
        }

        if (picked && picked !== global.stage) {
            log('под курсором интерфейс Shell — не трогаем');
            return null;
        }

        const ws = global.workspace_manager.get_active_workspace();
        const windows = global.get_window_actors()
            .map(a => a.meta_window)
            .filter(w => w && !w.minimized && w.located_on_workspace(ws));
        const sorted = global.display.sort_windows_by_stacking(windows);

        for (let i = sorted.length - 1; i >= 0; i--) {
            const rect = sorted[i].get_frame_rect();
            if (x >= rect.x && x < rect.x + rect.width &&
                y >= rect.y && y < rect.y + rect.height)
                return sorted[i];
        }
        return null;
    }

    _isKitty(win) {
        const wmClass = win.get_wm_class();
        if (!wmClass)
            return false;
        const low = wmClass.toLowerCase();
        // kitty на Wayland отдаёт app_id в WM_CLASS; на всякий случай
        // принимаем и вариант вида «чего-то.kitty».
        return low === WM_CLASS || low.endsWith(`.${WM_CLASS}`);
    }
}
