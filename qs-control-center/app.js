// app.js — вся логика расширения. Загружается загрузчиком из extension.js
// с cache-busting (?v=…): GJS кэширует ESM-модули на процесс, поэтому без
// этого disable/enable не подхватывал бы правки кода. layout.js грузится
// с той же меткой.

import GLib from 'gi://GLib';

import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as Mpris from 'resource:///org/gnome/shell/ui/mpris.js';

const LOG_PREFIX = 'qs-control-center';
const stamp = globalThis.__qsCcStamp ?? '0';

const {CcLayout} = await import(`./layout.js?v=${stamp}`);

// Медиа-тайл (этап C) — свой виджет. Модуль грузим отдельно и терпим его
// отсутствие: поломка медиа не должна уносить раскладку QS (shell-version
// закреплён на 48, поэтому mpris.js выше стабилен).
let CcMediaTile = null;
try {
    ({CcMediaTile} = await import(`./media.js?v=${stamp}`));
} catch (e) {
    console.error(`${LOG_PREFIX}: media.js не загрузился: ${e.message}`);
}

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
    'media',
    // «Режим питания» — двухстрочная подпись (профиль в подзаголовке),
    // в половину ширины она обрезается («Режим пит…» / «Производитель…»).
    'power',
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
        this._childRemovedId = 0;
        this._idleId = 0;
        this._disabling = false;
        this._iconSignals = new Map();
        this._mediaSource = null;
        this._mediaTile = null;
        this._players = [];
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
        for (const item of items)
            item._ccKind = this._classify(item);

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
