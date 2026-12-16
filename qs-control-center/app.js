// app.js — вся логика расширения. Загружается загрузчиком из extension.js
// с cache-busting (?v=…): GJS кэширует ESM-модули на процесс, поэтому без
// этого disable/enable не подхватывал бы правки кода. layout.js грузится
// с той же меткой.

import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import GObject from 'gi://GObject';
import Pango from 'gi://Pango';
import St from 'gi://St';

import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as Mpris from 'resource:///org/gnome/shell/ui/mpris.js';
import {QuickToggle} from 'resource:///org/gnome/shell/ui/quickSettings.js';

const LOG_PREFIX = 'qs-control-center';
const stamp = globalThis.__qsCcStamp ?? '0';

const {CcLayout} = await import(`./layout.js?v=${stamp}`);

// «Не беспокоить»: в GNOME Shell 48 (js/ui/status, панель.js) отдельного
// переключателя QS ещё нет — он появился в 49. По мокапу qs-glass v3 плитка
// нужна, поэтому это наш QuickToggle на штатном ключе
// org.gnome.desktop.notifications show-banners (новых ключей gsettings нет:
// тот же ключ, что читает Shell и индикатор уведомлений).
const CcDndToggle = GObject.registerClass({
    GTypeName: `CcDndToggle_${stamp}`,
}, class CcDndToggle extends QuickToggle {
    _init() {
        super._init({
            title: 'Не беспокоить',
            iconName: 'notifications-disabled-symbolic',
            // QuickToggle без toggle_mode не меняет checked сам до clicked,
            // и обработчик записал бы прежнее значение show-banners.
            toggle_mode: true,
        });
        this.add_style_class_name('cc-dnd-toggle');

        this._settings = new Gio.Settings({
            schema_id: 'org.gnome.desktop.notifications',
        });
        this._changedId = this._settings.connect('changed::show-banners',
            () => this._sync());

        // Как DarkModeToggle в Shell: checked — текущее состояние DND
        // (show-banners=false). С toggle_mode Clutter уже переключил checked
        // до clicked, поэтому новое show-banners = !checked.
        this.connect('clicked', () => {
            this._settings.set_boolean('show-banners', !this.checked);
        });
        this.connect('destroy', () => {
            if (this._settings && this._changedId) {
                this._settings.disconnect(this._changedId);
                this._changedId = 0;
            }
            this._settings = null;
        });

        this._sync();
    }

    _sync() {
        if (!this._settings)
            return;
        this.checked = !this._settings.get_boolean('show-banners');
    }
});

// Медиа-тайл (этап C) — свой виджет. Модуль грузим отдельно и терпим его
// отсутствие: поломка медиа не должна уносить раскладку QS (shell-version
// закреплён на 48, поэтому mpris.js выше стабилен).
let CcMediaTile = null;
try {
    ({CcMediaTile} = await import(`./media.js?v=${stamp}`));
} catch (e) {
    console.error(`${LOG_PREFIX}: media.js не загрузился: ${e.message}`);
}

// Порядок плиток в сетке — по мокапу qs-glass v3 (шапка → Wi-Fi/Bluetooth →
// медиа → слайдеры → «Не беспокоить»/«Тёмный стиль» → нижний ряд). Плитки,
// которых нет (Bluetooth без адаптера, ночной свет без поддержки), просто
// выпадают — сетка перестраивается.
const ORDER = [
    'header',
    'network',
    'bluetooth',
    'media',
    'volume-out',
    'volume-in',
    'brightness',
    'dnd',
    'dark-mode',
    'system',
];

// Сколько колонок занимает плитка: 2 — полная ширина, 1 — половина.
// «Режим питания» по мокапу v3 убран (скрыт в _hideItem), поэтому его нет ни
// в ORDER, ни здесь.
const FULL_WIDTH = new Set([
    'header',
    'media',
    'volume-out',
    'volume-in',
    'brightness',
    'system',
]);

// Плитки высотой больше одного ряда: по мокапу v3 таких нет (медиа-тайл —
// одна строка 2×1); механизм row-span в layout.js остаётся на будущее.
const ROW_SPAN = {};

export class App {
    constructor(extension) {
        this._extension = extension;
        this._menu = null;
        this._grid = null;
        this._layout = null;
        this._oldLayout = null;
        this._placeholder = null;
        this._childrenChangedId = 0;
        this._childRemovedId = 0;
        this._idleId = 0;
        this._disabling = false;
        this._iconSignals = new Map();
        this._mediaSource = null;
        this._mediaTile = null;
        this._players = [];
        this._header = null;
        this._dndToggle = null;
        // Плитка → {kind, cleanups}: доделку можно снять и применить заново
        // при смене вида (например, значок появился не сразу).
        this._decorated = new Map();
        this._collecting = null;
        this._cleanups = [];
    }

    enable() {
        this._disabling = false;
        this._menu = Main.panel.statusArea.quickSettings?.menu ?? null;
        this._grid = this._menu?._grid ?? null;

        if (!this._grid) {
            console.warn(`${LOG_PREFIX}: сетка QS не найдена, ничего не делаю`);
            return;
        }

        this._oldLayout = this._grid.layout_manager;
        this._placeholder = this._oldLayout?._overlay ?? null;

        if (!this._placeholder) {
            console.warn(`${LOG_PREFIX}: не нашёл placeholder сетки QS`);
            return;
        }

        this._layout = new CcLayout(this._placeholder, {nColumns: 2});
        this._grid.layout_manager = this._layout;

        this._enableRedesign();
        this._enableMedia();
        this._arrange();

        // Внешние индикаторы (appindicator, расширения) добавляют и убирают
        // плитки позже — пересобираем раскладку после каждого изменения
        // (исчезнувшие дети заодно теряют подписки на значок).
        this._childrenChangedId = this._grid.connect('child-added',
            () => this._queueArrange());
        this._childRemovedId = this._grid.connect('child-removed',
            () => this._queueArrange());

        this._grid.add_style_class_name('cc-grid');
        console.log(`${LOG_PREFIX}: enabled (v=${stamp})`);
    }

    disable() {
        // Выключение: _arrange() больше не нужен, а его вызовы из teardown
        // медиа (уничтожение тайла) заново навесили бы подписки на значки.
        this._disabling = true;

        if (this._idleId) {
            GLib.source_remove(this._idleId);
            this._idleId = 0;
        }

        // Отписки от значков — до того, как медиа-тайл уничтожен.
        this._disconnectIcons();

        // Тайл убираем из сетки, пока наша раскладка ещё стоит.
        this._disableMedia();

        // Шапка/«Не беспокоить» и правки штатных плиток (переключатели,
        // проценты, нижний ряд) — тоже до возврата стоковой раскладки.
        this._disableRedesign();

        if (this._childrenChangedId) {
            this._grid?.disconnect(this._childrenChangedId);
            this._childrenChangedId = 0;
        }

        if (this._childRemovedId) {
            this._grid?.disconnect(this._childRemovedId);
            this._childRemovedId = 0;
        }

        if (this._grid && this._oldLayout) {
            this._grid.remove_style_class_name('cc-grid');
            this._grid.layout_manager = this._oldLayout;
            this._grid.queue_relayout();
        }

        this._layout = null;
        this._oldLayout = null;
        this._placeholder = null;
        this._grid = null;
        this._menu = null;
        this._disabling = false;
        console.log(`${LOG_PREFIX}: disabled`);
    }

    /** Вид плитки по стилю и значку — штатный API классов St. */
    _classify(item) {
        const classes = item.get_style_class_name() ?? '';
        const icon = (item.iconName ?? '').replace('-symbolic', '');

        if (classes.includes('cc-header'))
            return 'header';
        if (classes.includes('cc-dnd-toggle'))
            return 'dnd';

        if (classes.includes('quick-settings-system-item'))
            return 'system';

        if (classes.includes('quick-slider')) {
            if (icon.startsWith('display-brightness'))
                return 'brightness';
            if (icon.startsWith('microphone') ||
                icon.startsWith('audio-input-microphone'))
                return 'volume-in';
            return 'volume-out';
        }

        if (icon.startsWith('network-') || icon.startsWith('network-wireless'))
            return 'network';
        if (icon.startsWith('bluetooth'))
            return 'bluetooth';
        if (icon.startsWith('power-profile'))
            return 'power';
        if (icon.startsWith('dark-mode'))
            return 'dark-mode';
        if (icon.startsWith('night-light'))
            return 'night-light';
        if (icon.startsWith('notifications'))
            return 'dnd';

        if (item.constructor?.name === 'CcMediaTile')
            return 'media';

        return 'other';
    }

    _items() {
        return this._grid.get_children()
            .filter(child => child !== this._placeholder);
    }

    /** Перестроить раскладку на ближайшем idle, склеивая частые запросы. */
    _queueArrange() {
        if (this._disabling || this._idleId)
            return;

        this._idleId = GLib.idle_add(GLib.PRIORITY_DEFAULT, () => {
            this._idleId = 0;
            this._arrange();
            return GLib.SOURCE_REMOVE;
        });
    }

    /**
     * Следим за появлением значка у плитки: в момент первого `_arrange()`
     * (сразу после `enable()`) у переключателей `iconName` ещё пуст, и без
     * повторного прохода плитка осталась бы в конце сетки как `other`.
     */
    _watchIcons(items) {
        const present = new Set(items);

        for (const [item, id] of this._iconSignals) {
            if (present.has(item))
                continue;
            this._iconSignals.delete(item);
            try {
                item.disconnect(id);
            } catch (e) {
                // Плитку уже уничтожили (плеер ушёл, индикатор исчез).
            }
        }

        for (const item of items) {
            if (this._iconSignals.has(item))
                continue;
            if (!item.find_property?.('icon-name'))
                continue;
            this._iconSignals.set(item,
                item.connect('notify::icon-name', () => {
                    // Перекладываем сетку, только если от значка зависит вид
                    // плитки (у слайдеров громкости значок меняется на каждый
                    // шаг, но вид остаётся прежним).
                    if (item._ccKind !== this._classify(item))
                        this._queueArrange();
                }));
        }
    }

    _disconnectIcons() {
        for (const [item, id] of this._iconSignals) {
            try {
                item.disconnect(id);
            } catch (e) {
                // Объект мог быть уничтожен вместе с плиткой.
            }
        }
        this._iconSignals.clear();
    }

    _arrange() {
        if (this._disabling || !this._grid || !this._layout)
            return;

        const items = this._items();

        // Вид считаем каждый раз: значок у переключателя появляется после
        // первого прохода, и закэшированный `'other'` так и остался бы.
        for (const item of items) {
            item._ccKind = this._classify(item);
            this._decorate(item, item._ccKind);
        }

        this._watchIcons(items);

        const rank = kind => {
            const idx = ORDER.indexOf(kind);
            return idx === -1 ? ORDER.length : idx;
        };

        const ordered = items
            .map((item, index) => ({item, index}))
            .sort((a, b) => {
                const diff = rank(a.item._ccKind) - rank(b.item._ccKind);
                return diff !== 0 ? diff : a.index - b.index;
            })
            .map(({item}) => item);

        for (const item of ordered) {
            const kind = item._ccKind;
            this._layout.child_set_property(this._grid, item,
                'column-span', FULL_WIDTH.has(kind) ? 2 : 1);
            this._layout.child_set_property(this._grid, item,
                'row-span', ROW_SPAN[kind] ?? 1);
        }

        console.log(`${LOG_PREFIX}: arrange ${items.length} items: ` +
            ordered.map(i => `${i._ccKind}(${i.iconName ?? '?'})`).join(', '));

        // Порядок детей = порядок раскладки; placeholder держим на месте.
        const phIndex = this._grid.get_children().indexOf(this._placeholder);
        let slot = 0;
        for (const item of ordered) {
            if (slot === phIndex)
                slot++;
            this._grid.set_child_at_index(item, slot++);
        }

        this._layout.layout_changed();
    }

    // --- Редизайн по мокапу qs-glass v3 (этап D) ------------------------
    //
    // Шапка и «Не беспокоить» — свои виджеты в сетке; переключатели, проценты
    // слайдеров и нижний ряд доделываются на штатных плитках Shell (классы
    // cc-*). В disable() всё это снимается, чтобы стоковый QS остался целым.

    _enableRedesign() {
        this._header = this._createHeader();
        this._grid.add_child(this._header);

        this._dndToggle = new CcDndToggle();
        this._grid.add_child(this._dndToggle);
    }

    _disableRedesign() {
        for (const entry of [...this._decorated.values()].reverse())
            this._runCleanups(entry.cleanups);
        this._decorated.clear();
        this._runCleanups(this._cleanups);
        this._cleanups = [];

        if (this._dndToggle) {
            this._dndToggle.destroy();
            this._dndToggle = null;
        }
        if (this._header) {
            this._header.destroy();
            this._header = null;
        }
    }

    _createHeader() {
        const header = new St.BoxLayout({
            style_class: 'cc-header',
            x_expand: true,
        });

        const icon = new St.Icon({
            style_class: 'cc-header-icon',
            icon_name: 'video-display-symbolic',
            y_align: Clutter.ActorAlign.CENTER,
        });
        header.add_child(icon);

        const title = new St.Label({
            style_class: 'cc-header-title',
            y_align: Clutter.ActorAlign.CENTER,
        });
        title.text = 'Рабочий стол';
        header.add_child(title);

        const divider = new St.Widget({
            style_class: 'cc-header-divider',
            y_align: Clutter.ActorAlign.CENTER,
        });
        header.add_child(divider);

        const dot = new St.Widget({
            style_class: 'cc-status-dot',
            y_align: Clutter.ActorAlign.CENTER,
        });
        header.add_child(dot);

        const status = new St.Label({
            style_class: 'cc-header-status',
            y_align: Clutter.ActorAlign.CENTER,
        });
        status.text = 'Активно';
        header.add_child(status);

        return header;
    }

    _runCleanups(cleanups) {
        for (const undo of cleanups.reverse()) {
            try {
                undo();
            } catch (e) {
                // Плитку/актор уже могли уничтожить (внешний индикатор ушёл).
            }
        }
    }

    /** Очистка текущей доделки (в `_decorate`) или общая (вне её). */
    _onCleanup(fn) {
        if (this._collecting)
            this._collecting.push(fn);
        else
            this._cleanups.push(fn);
    }

    /** Доделка штатных плиток; переигрывается, если вид плитки сменился. */
    _decorate(item, kind) {
        const prev = this._decorated.get(item) ?? null;
        if (prev && prev.kind === kind)
            return;

        // Вид сменился (сначала значок был пуст → 'other', потом появился):
        // снимаем прежнюю доделку и применяем по новому виду.
        if (prev) {
            this._runCleanups(prev.cleanups);
            this._decorated.delete(item);
        }

        // 'other' не запоминаем: вид ещё не определился, следующий
        // _arrange() попробует снова (иначе поздно распознанный `power`
        // не скроется, а плитка останется без доделки).
        if (kind === 'other')
            return;

        const cleanups = [];
        const prevCollecting = this._collecting;
        this._collecting = cleanups;
        try {
            switch (kind) {
            case 'header':
            case 'media':
            case 'other':
            case 'night-light':
                return;
            case 'power':
                // «Режим питания» по мокапу v3 не показываем (но плитка остаётся
                // в дереве: её вид/лог нужны check-qs и возврату при disable).
                this._hideItem(item);
                return;
            case 'system':
                this._decorateSystem(item);
                return;
            case 'volume-out':
            case 'volume-in':
            case 'brightness':
                this._decorateSlider(item);
                return;
            case 'network':
            case 'bluetooth':
            case 'dnd':
            case 'dark-mode':
                this._decorateTile(item, kind);
                return;
            default:
                return;
            }
        } finally {
            this._collecting = prevCollecting;
            if (cleanups.length)
                this._decorated.set(item, {kind, cleanups});
        }
    }

    _hideItem(item) {
        const wasVisible = item.visible;
        item.hide();
        let hideId = 0;
        hideId = item.connect('notify::visible', () => {
            if (item.visible)
                item.hide();
        });
        this._onCleanup(() => {
            try {
                item.disconnect(hideId);
            } catch (e) {
                // Плитки уже нет — ок.
            }
            item.visible = wasVisible;
        });
    }

    /**
     * Плитка (в т.ч. внутренняя у сплита Wi-Fi/Bluetooth): общий зазор
     * иконка↔текст из stylesheet.css (cc-tile-box), у DND/Тёмного стиля —
     * macOS-переключатель 40×24.
     */
    _decorateTile(item, kind) {
        let box = item.child ?? null;

        if ((item.get_style_class_name() ?? '').includes('quick-toggle-has-menu')) {
            const contents = box?.get_first_child?.() ?? null;
            if (contents)
                box = contents.child ?? null;
        }

        if (!box)
            return;

        box.add_style_class_name('cc-tile-box');
        this._onCleanup(() => {
            box.remove_style_class_name('cc-tile-box');
        });

        if (kind === 'dnd' || kind === 'dark-mode')
            this._addSwitch(item, box);
    }

    _addSwitch(item, box) {
        const padL = new St.Widget({style_class: 'cc-switch-pad'});
        const knob = new St.Widget({
            style_class: 'cc-switch-knob',
            y_align: Clutter.ActorAlign.CENTER,
        });
        const padR = new St.Widget({style_class: 'cc-switch-pad'});
        const sw = new St.BoxLayout({
            style_class: 'cc-switch',
            y_align: Clutter.ActorAlign.CENTER,
        });
        sw.add_child(padL);
        sw.add_child(knob);
        sw.add_child(padR);

        const sync = () => {
            padL.x_expand = item.checked;
            padR.x_expand = !item.checked;
        };
        const id = item.connect('notify::checked', sync);
        sync();
        box.add_child(sw);

        this._onCleanup(() => {
            try {
                item.disconnect(id);
            } catch (e) {
                // Плитки уже нет — ок.
            }
            sw.destroy();
        });
    }

    _decorateSlider(item) {
        const box = item.child ?? null;
        if (!box)
            return;

        box.add_style_class_name('cc-slider-box');
        const changed = [];

        let firstIcon = true;
        for (const child of box.get_children()) {
            const cls = child.get_style_class_name?.() ?? '';
            if (!cls.includes('icon-button') && !cls.includes('slider-bin'))
                continue;

            const klass = cls.includes('slider-bin') ? 'cc-slider-bin'
                : firstIcon ? 'cc-slider-icon' : 'cc-slider-menu';
            if (cls.includes('icon-button'))
                firstIcon = false;

            child.add_style_class_name(klass);
            changed.push({
                child,
                klass,
                yExpand: child.y_expand,
                yAlign: child.y_align,
                visible: child.visible,
            });

            if (cls.includes('icon-button')) {
                // Круг значка 36 px, а не кнопка во всю высоту пилюли.
                child.y_expand = false;
                child.y_align = Clutter.ActorAlign.CENTER;
            }
            // Стрелка меню в мокапе не нужна — скрываем, чтобы полосы
            // громкости и микрофона были одной длины.
            if (klass === 'cc-slider-menu')
                child.visible = false;
        }

        const label = new St.Label({
            style_class: 'cc-slider-value',
            y_align: Clutter.ActorAlign.CENTER,
        });
        label.clutter_text.set_line_alignment(Pango.Alignment.RIGHT);
        box.add_child(label);

        const slider = item.slider ?? null;
        const update = () => {
            const value = slider?.value ?? 0;
            label.text = `${Math.max(0, Math.round(value * 100))}%`;
        };
        let valueId = 0;
        if (slider)
            valueId = slider.connect('notify::value', update);
        update();

        this._onCleanup(() => {
            if (slider && valueId) {
                try {
                    slider.disconnect(valueId);
                } catch (e) {
                    // Слайдер уже уничтожен — ок.
                }
            }
            label.destroy();
            box.remove_style_class_name('cc-slider-box');
            for (const {child, klass, yExpand, yAlign, visible} of changed) {
                try {
                    child.remove_style_class_name(klass);
                    child.y_expand = yExpand;
                    child.y_align = yAlign;
                    child.visible = visible;
                } catch (e) {
                    // Плитки уже нет — ок.
                }
            }
        });
    }

    /**
     * Нижний ряд: пилюля «Настройки» 184×56 с иконкой и подписью, разделитель,
     * снимок/блокировка 54, питание 66. Порядок детей SystemItem в Shell 48:
     * powerToggle, laptopSpacer, screenshot, settings, desktopSpacer, lock,
     * shutdown — переставляем под мокап (settings → divider → spacer → ...).
     */
    _decorateSystem(item) {
        const box = item.child ?? null;
        if (!box)
            return;

        box.add_style_class_name('cc-system-box');
        const original = box.get_children();
        const savedAlign = new Map();
        const tagged = [];

        let settings = null;
        let shot = null;
        let lock = null;
        let power = null;

        for (const child of original) {
            const cls = child.get_style_class_name?.() ?? '';
            if (!cls.includes('icon-button'))
                continue;
            const iconName = child.iconName ?? '';
            if (iconName.includes('screenshooter'))
                shot = child;
            else if (iconName.includes('lock'))
                lock = child;
            else if (iconName.includes('shutdown'))
                power = child;
            else if (!settings)
                settings = child;
        }

        const align = (child, klass) => {
            if (!child)
                return;
            savedAlign.set(child, [child.x_expand, child.y_align, child.y_expand]);
            if (klass) {
                child.add_style_class_name(klass);
                tagged.push([child, klass]);
            }
            child.x_expand = false;
            child.y_expand = false;
            child.y_align = Clutter.ActorAlign.CENTER;
        };

        align(settings, 'cc-system-settings');
        align(shot, 'cc-system-shot');
        align(lock, 'cc-system-lock');
        align(power, 'cc-system-power');

        // В теме Win11-Menus `system-lock-screen-symbolic` ведёт на цветной
        // SVG и symbolic-отрисовкой даёт белый квадрат; настоящий замок —
        // `lock-symbolic`. Старое имя возвращаем в cleanup.
        const savedLockIcon = lock ? lock.iconName : null;
        if (lock && savedLockIcon !== null)
            lock.iconName = 'lock-symbolic';

        let content = null;
        let label = null;
        let settingsIcon = null;

        if (settings) {
            settingsIcon = settings.child ?? null;
            if (settingsIcon) {
                settingsIcon.add_style_class_name('cc-settings-icon');
                content = new St.BoxLayout({
                    style_class: 'cc-settings-content',
                    y_align: Clutter.ActorAlign.CENTER,
                });
                label = new St.Label({
                    style_class: 'cc-settings-label',
                    y_align: Clutter.ActorAlign.CENTER,
                });
                label.text = 'Настройки';
                settings.set_child(content);
                content.add_child(settingsIcon);
                content.add_child(label);
            }
        }

        const divider = new St.Widget({
            style_class: 'cc-system-divider',
            y_align: Clutter.ActorAlign.CENTER,
        });
        box.add_child(divider);

        const spacers = original.filter(child => {
            const cls = child.get_style_class_name?.() ?? '';
            return cls === '' && (child.get_children?.().length ?? 0) === 0;
        });

        const order = [settings, divider, ...spacers, shot, lock, power]
            .filter(Boolean);
        order.forEach((child, index) => {
            try {
                box.set_child_at_index(child, index);
            } catch (e) {
                // Не критично: останется на прежнем месте.
            }
        });

        this._onCleanup(() => {
            divider.destroy();

            if (content) {
                if (settingsIcon && settingsIcon.get_parent() === content)
                    content.remove_child(settingsIcon);
                if (settingsIcon) {
                    settingsIcon.remove_style_class_name('cc-settings-icon');
                    try {
                        settings.set_child(settingsIcon);
                    } catch (e) {
                        // settings уже уничтожен — ок.
                    }
                }
                content.destroy();
            } else if (label) {
                label.destroy();
            }

            original.forEach((child, index) => {
                try {
                    if (child.get_parent() === box)
                        box.set_child_at_index(child, index);
                } catch (e) {
                    // Ребёнка уже нет — ок.
                }
            });

            box.remove_style_class_name('cc-system-box');
            for (const [child, klass] of tagged) {
                try {
                    child.remove_style_class_name(klass);
                } catch (e) {
                    // Плитки уже нет — ок.
                }
            }
            for (const [child, [xExpand, yAlign, yExpand]] of savedAlign) {
                try {
                    child.x_expand = xExpand;
                    child.y_align = yAlign;
                    child.y_expand = yExpand;
                } catch (e) {
                    // Плитки уже нет — ок.
                }
            }
            if (lock && savedLockIcon !== null) {
                try {
                    lock.iconName = savedLockIcon;
                } catch (e) {
                    // Кнопки уже нет — ок.
                }
            }
        });
    }

    // --- Медиа-тайл (этап C) -------------------------------------------
    //
    // Источник данных — штатный MprisSource: один экземпляр на включение.
    // Своего D-Bus-кода нет. 'player-added' приходит, когда у плеера
    // появляется CanPlay (а не только при старте), 'player-removed' — когда
    // он его теряет или исчезает с шины, поэтому список игроков ведём сами.

    _enableMedia() {
        if (!CcMediaTile) {
            console.warn(`${LOG_PREFIX}: media.js нет, медиа-тайл выключен`);
            return;
        }

        this._mediaSource = new Mpris.MprisSource();
        this._mediaSource.connectObject(
            'player-added', (_, player) => this._onPlayerAdded(player),
            'player-removed', (_, player) => this._onPlayerRemoved(player),
            this);

        // Плееры, которые уже были на шине к моменту включения.
        for (const player of this._mediaSource.players)
            this._onPlayerAdded(player);

        console.log(`${LOG_PREFIX}: media ready`);
    }

    _disableMedia() {
        this._destroyMediaTile();

        // Подписки на 'changed' всех известных игроков (собственник — App).
        for (const player of this._players)
            player.disconnectObject(this);
        this._players = [];

        if (this._mediaSource) {
            this._mediaSource.disconnectObject(this);
            this._mediaSource = null;
        }
    }

    _onPlayerAdded(player) {
        if (!this._players.includes(player)) {
            this._players.push(player);
            // Смену статуса и трека тайл обновляет сам (у него своя
            // подписка); здесь следим только за сменой активного игрока.
            player.connectObject('changed', () => this._onPlayerChanged(), this);
        }

        this._syncMedia();
    }

    _onPlayerRemoved(player) {
        player.disconnectObject(this);
        this._players = this._players.filter(p => p !== player);
        this._syncMedia();
    }

    /**
     * Пришёл 'changed' от любого известного игрока: если активный игрок
     * сменился (заиграл другой, текущий встал на паузу), перепривязываем тайл.
     * Смена трека/обложки активного игрока сюда не приводит — тайл обновляет
     * её сам по своей подписке.
     */
    _onPlayerChanged() {
        if (!this._mediaTile)
            return;

        if (this._mediaTile.player !== this._activePlayer())
            this._syncMedia();
    }

    /** Играющий плеер, иначе первый известный. */
    _activePlayer() {
        return this._players.find(p => p.status === 'Playing') ??
            this._players[0] ?? null;
    }

    _syncMedia() {
        if (!this._grid)
            return;

        const player = this._activePlayer();

        // Нет игрока — нет тайла (пустой плашки быть не должно).
        if (!player) {
            this._destroyMediaTile();
            return;
        }

        if (!this._mediaTile) {
            this._mediaTile = new CcMediaTile();
            this._mediaTile.setPlayer(player);
            this._grid.add_child(this._mediaTile);
        } else {
            this._mediaTile.setPlayer(player);
        }

        this._arrange();
    }

    _destroyMediaTile() {
        if (!this._mediaTile)
            return;

        this._mediaTile.setPlayer(null);
        this._mediaTile.destroy();
        this._mediaTile = null;

        this._arrange();
    }
}
