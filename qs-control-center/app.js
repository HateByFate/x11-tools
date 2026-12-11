// app.js — вся логика расширения. Загружается загрузчиком из extension.js
// с cache-busting (?v=…): GJS кэширует ESM-модули на процесс, поэтому без
// этого disable/enable не подхватывал бы правки кода. layout.js грузится
// с той же меткой.

import GLib from 'gi://GLib';

import * as Main from 'resource:///org/gnome/shell/ui/main.js';

const LOG_PREFIX = 'qs-control-center';
const stamp = globalThis.__qsCcStamp ?? '0';

const {CcLayout} = await import(`./layout.js?v=${stamp}`);

// Порядок плиток в сетке. Плитки, которых нет (Bluetooth без адаптера,
// ночной свет без поддержки), просто выпадают — сетка перестраивается.
const ORDER = [
    'network',
    'bluetooth',
    'media',
    'power',
    'night-light',
    'dark-mode',
    'dnd',
    'volume-out',
    'volume-in',
    'brightness',
    'system',
];

// Сколько колонок занимает плитка: 2 — полная ширина, 1 — половина.
const FULL_WIDTH = new Set([
    'volume-out',
    'volume-in',
    'brightness',
    'system',
    'dnd',
]);

// Плитки высотой в два ряда (медиа-тайл).
const ROW_SPAN = {
    media: 2,
};

export class App {
    constructor(extension) {
        this._extension = extension;
        this._menu = null;
        this._grid = null;
        this._layout = null;
        this._oldLayout = null;
        this._placeholder = null;
        this._childrenChangedId = 0;
        this._idleId = 0;
    }

    enable() {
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

        this._arrange();

        // Внешние индикаторы (appindicator, расширения) добавляют плитки
        // позже — пересобираем раскладку после каждого добавления.
        this._childrenChangedId = this._grid.connect('child-added', () => {
            if (this._idleId)
                return;
            this._idleId = GLib.idle_add(GLib.PRIORITY_DEFAULT, () => {
                this._idleId = 0;
                this._arrange();
                return GLib.SOURCE_REMOVE;
            });
        });

        this._grid.add_style_class_name('cc-grid');
        console.log(`${LOG_PREFIX}: enabled (v=${stamp})`);
    }

    disable() {
        if (this._idleId) {
            GLib.source_remove(this._idleId);
            this._idleId = 0;
        }
        if (this._childrenChangedId) {
            this._grid?.disconnect(this._childrenChangedId);
            this._childrenChangedId = 0;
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
        console.log(`${LOG_PREFIX}: disabled`);
    }

    /** Вид плитки по стилю и значку — штатный API классов St. */
    _classify(item) {
        const classes = item.get_style_class_name() ?? '';
        const icon = (item.iconName ?? '').replace('-symbolic', '');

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

        if (item.constructor?.name === 'CcMediaTile')
            return 'media';

        return 'other';
    }

    _items() {
        return this._grid.get_children()
            .filter(child => child !== this._placeholder);
    }

    _arrange() {
        if (!this._grid || !this._layout)
            return;

        const items = this._items();

        for (const item of items) {
            if (!item._ccKind)
                item._ccKind = this._classify(item);
        }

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
}
