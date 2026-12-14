// Размытие поверхностей Shell через публичный Shell.BlurEffect (есть в Shell 48:
// Shell-16.gir — конструктор `new`, свойства `mode`, `radius`, `brightness`,
// перечисление BlurMode с режимами actor/background).
//
// Точки монтирования (сверено с ресурсами Shell 48 — resource:///org/gnome/shell/):
//   панель   — Main.panel (класс Panel из ui/panel.js, фон рисует CSS #panel);
//   поповеры — PopupMenu из ui/popupMenu.js: сам menu.actor — это BoxPointer с
//              прозрачным фоном и стрелкой, а видимый фон — menu.box
//              (St.BoxLayout со style_class popup-menu-content), поэтому эффект
//              вешается на box: стрелка не размывается, содержимое остаётся резким;
//   QS       — Main.panel.statusArea.quickSettings.menu — это тоже PopupMenu,
//              отдельных действий не требует (попадает в ветку поповеров);
//   dash     — Main.overview.dash (ui/dash.js). При включённом dash-to-dock
//              штатный dash скрыт, а своё размытие есть у DtD: пропускаем, чтобы
//              не получить двойное размытие.
//
// Режим BACKGROUND: размывается то, что ПОД актором, а не он сам — текст и иконки
// остаются чёткими. Он дороже ACTOR (содержимое снизу нельзя кэшировать), поэтому
// радиусы маленькие, а эффектов ровно столько, сколько видимых поверхностей.
//
// Код GNOME Shell (GPL) не копируется: только публичные импорты
// resource:///org/gnome/shell/... и Clutter/St API.

import Shell from 'gi://Shell';

import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import {PopupMenu} from 'resource:///org/gnome/shell/ui/popupMenu.js';

// Имя эффекта: по нему добавление идемпотентно (повторный enable не даёт
// двойного размытия) и снятие не задевает чужие эффекты.
export const EFFECT_NAME = 'vesper-blur';

// Параметры. Ориентир — Blur my Shell: brightness 0.6 (слегка притемняет
// размытое, чтобы белый текст читался на светлых обоях), радиусы 18–36.
// Панель тонкая — 18; поповеры и dash крупнее — 24.
export const BRIGHTNESS = 0.6;
export const PANEL_RADIUS = 18;
export const POPUP_RADIUS = 24;
export const DASH_RADIUS = 24;

// ExtensionState.ENABLED в Shell 48 равно 1 (extensions/extension.js).
// Числом — чтобы не тянуть ещё один импорт в surfaces.js.
const EXTENSION_STATE_ENABLED = 1;

const DASH_TO_DOCK_UUID = 'dash-to-dock@micxgx.gmail.com';

export class Surfaces {
    // log — функция (msg), обычно console.log с префиксом расширения.
    constructor(log) {
        this._log = log;
        this._blurred = new Set();

        // Подмена PopupMenu.open/close. Обёртки замкнуты на оригиналы и на
        // флаг _active: disable() не может гарантировать, что наша обёртка
        // уйдёт из цепочки прототипа (другое расширение могло обернуть метод
        // поверх нас), поэтому обёртка обязана уметь работать в режиме
        // простого делегирования — без размытия и без обращений к оригиналам
        // через this.
        this._active = false;
        this._origOpen = null;
        this._origClose = null;
        this._wrappedOpen = null;
        this._wrappedClose = null;
    }

    enable() {
        this._panel();
        this._popups();
        this._dash();
    }

    disable() {
        this._unhookPopups();
        // Снимаем эффекты со всех акторов, которые трогали: панель, открытые
        // поповеры, dash. Актор мог быть уничтожен — не падаем.
        for (const actor of Array.from(this._blurred))
            this._remove(actor);
        this._blurred.clear();
    }

    // --- панель ---------------------------------------------------------

    _panel() {
        if (!Main.panel) {
            this._log('panel: Main.panel не найден — пропуск');
            return;
        }
        try {
            this._add(Main.panel, PANEL_RADIUS);
            this._log(`panel: blur on (radius ${PANEL_RADIUS})`);
        } catch (e) {
            this._log(`panel: ошибка: ${e.message}`);
        }
    }

    // --- поповеры (включая быстрые настройки) ---------------------------

    _popups() {
        const proto = PopupMenu.prototype;

        // Наши обёртки уже на месте прототипа (повторный enable на этом же
        // объекте): второй раз не оборачиваем, только включаем размытие.
        if (this._wrappedOpen && proto.open === this._wrappedOpen) {
            this._active = true;
            this._log('popups: уже подключены');
            return;
        }

        // Оригиналы берём в локальные константы: обёртка замкнута на них,
        // поэтому остаётся работоспособной, даже если поля _origOpen/_origClose
        // потом перезапишут или обнулят.
        const origOpen = proto.open;
        const origClose = proto.close;
        this._origOpen = origOpen;
        this._origClose = origClose;

        const self = this;

        // open() у PopupMenu ничего не возвращает, но сохраняем результат:
        // подмена не должна менять поведение меню.
        this._wrappedOpen = function (animate) {
            const wasOpen = this.isOpen;
            const result = origOpen.call(this, animate);
            // Выключены — только делегируем: обёртка может остаться в цепочке
            // прототипа под обёрткой другого расширения.
            if (!self._active)
                return result;
            // Эффект только на переходе «закрыто → открыто»: повторный open()
            // у уже открытого меню ничего не меняет.
            if (!wasOpen && this.isOpen) {
                try {
                    self._add(this.box, POPUP_RADIUS);
                } catch (e) {
                    self._log(`popup: ошибка: ${e.message}`);
                }
            }
            return result;
        };

        this._wrappedClose = function (animate) {
            const result = origClose.call(this, animate);
            if (!self._active)
                return result;
            try {
                self._remove(this.box);
            } catch (e) {
                self._log(`popup: ошибка снятия: ${e.message}`);
            }
            return result;
        };

        proto.open = this._wrappedOpen;
        proto.close = this._wrappedClose;
        this._active = true;
        this._log('popups: hooked (PopupMenu.open/close)');
    }

    _unhookPopups() {
        const proto = PopupMenu.prototype;

        // 1. Гасим размытие в наших обёртках. Если они остаются в цепочке
        // (поверх них — обёртка другого расширения), они переходят в режим
        // простого делегирования и падать на обнулённых ссылках не будут.
        this._active = false;

        // 2. Прототип восстанавливаем, только если на месте именно наша
        // обёртка. Чужую не трогаем: она сама вернёт свой оригинал, а её
        // оригинал — наша уже выключенная обёртка, что безопасно.
        if (this._wrappedOpen && proto.open === this._wrappedOpen)
            proto.open = this._origOpen;
        if (this._wrappedClose && proto.close === this._wrappedClose)
            proto.close = this._origClose;

        // 3. Ссылки на оригиналы и обёртки НЕ обнуляем: на них держится
        // замыкание, а _wrappedOpen нужен как признак «уже подключены» при
        // повторном enable. Объект живёт столько же, сколько наша обёртка, —
        // это несколько ссылок, течь некуда.
    }

    // --- dash -----------------------------------------------------------

    _dash() {
        if (this._dashToDockEnabled()) {
            this._log('dash: skip (dash-to-dock активен)');
            return;
        }

        const dash = Main.overview?.dash ?? null;
        if (!dash) {
            this._log('dash: Main.overview.dash не найден — пропуск');
            return;
        }
        try {
            this._add(dash, DASH_RADIUS);
            this._log(`dash: blur on (radius ${DASH_RADIUS})`);
        } catch (e) {
            this._log(`dash: ошибка: ${e.message}`);
        }
    }

    _dashToDockEnabled() {
        try {
            const ext = Main.extensionManager?.lookup(DASH_TO_DOCK_UUID);
            return !!ext && ext.state === EXTENSION_STATE_ENABLED;
        } catch (e) {
            // Нет extensionManager — считаем, что DtD нет.
            return false;
        }
    }

    // --- эффект ---------------------------------------------------------

    _add(actor, radius) {
        if (!actor)
            return;

        // Именованный эффект: если он уже есть (повторный enable, повторный
        // open), второй не добавляем — двойного размытия не будет.
        if (actor.get_effect?.(EFFECT_NAME))
            return;

        const effect = new Shell.BlurEffect({
            mode: Shell.BlurMode.BACKGROUND,
            radius,
            brightness: BRIGHTNESS,
        });
        actor.add_effect_with_name(EFFECT_NAME, effect);
        this._blurred.add(actor);
    }

    _remove(actor) {
        if (!actor)
            return;
        try {
            actor.remove_effect_by_name(EFFECT_NAME);
        } catch (e) {
            // Актор уже уничтожен вместе с меню — снимать нечего.
        }
        this._blurred.delete(actor);
    }
}
