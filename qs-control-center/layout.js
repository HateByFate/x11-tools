// CcLayout — сетка для меню быстрых настроек с поддержкой row-span.
//
// Штатный QuickSettingsLayout (GNOME 48) умеет только column-span: все ряды
// одинаковой высоты, «высокая» плитка медиаплеера невозможна. Здесь та же
// идея, но с двумя отличиями:
//   * у ребёнка есть row-span, ряд высотой подстраивается под него;
//   * элементы расставляются автоматически в свободные ячейки (row-major),
//     поэтому раскладка задаётся порядком детей в сетке.
//
// Поведение с всплывающими подменю сохранено: placeholder (клон оверлея
// подменю) резервирует высоту, а ряды ниже открытого подменю сдвигаются вниз.
// Код GNOME Shell не копирован: используется публичный Clutter.LayoutManager.

import Clutter from 'gi://Clutter';
import GObject from 'gi://GObject';
import GLib from 'gi://GLib';

// Метка загрузки: GType нельзя зарегистрировать дважды, а модуль при
// перезагрузке расширения импортируется заново — имена GType делаем
// уникальными на каждую загрузку.
const stamp = globalThis.__qsCcStamp ?? '0';

/** Мета ребёнка: сколько колонок и рядов он занимает. */
export const CcLayoutMeta = GObject.registerClass({
    GTypeName: `QsCcLayoutMeta_${stamp}`,
    Properties: {
        'column-span': GObject.ParamSpec.int(
            'column-span', null, null,
            GObject.ParamFlags.READWRITE,
            1, GLib.MAXINT32, 1),
        'row-span': GObject.ParamSpec.int(
            'row-span', null, null,
            GObject.ParamFlags.READWRITE,
            1, GLib.MAXINT32, 1),
    },
}, class CcLayoutMeta extends Clutter.LayoutMeta {});

export const CcLayout = GObject.registerClass({
    GTypeName: `QsCcLayout_${stamp}`,
    Properties: {
        'row-spacing': GObject.ParamSpec.int(
            'row-spacing', null, null,
            GObject.ParamFlags.READWRITE,
            0, GLib.MAXINT32, 0),
        'column-spacing': GObject.ParamSpec.int(
            'column-spacing', null, null,
            GObject.ParamFlags.READWRITE,
            0, GLib.MAXINT32, 0),
        'n-columns': GObject.ParamSpec.int(
            'n-columns', null, null,
            GObject.ParamFlags.READWRITE,
            1, GLib.MAXINT32, 1),
    },
}, class CcLayout extends Clutter.LayoutManager {
    _init(overlay, params) {
        super._init(params);

        this._overlay = overlay;
        this._container = null;
        this._rowSpacing = 0;
        this._columnSpacing = 0;
    }

    get _rowGap() {
        return this._rowSpacing;
    }

    get _colGap() {
        return this._columnSpacing;
    }

    vfunc_get_child_meta_type() {
        return CcLayoutMeta.$gtype;
    }

    vfunc_set_container(container) {
        this._container?.disconnectObject(this);
        this._container = container;

        if (!container)
            return;

        this._container.connectObject('style-changed',
            () => this._containerStyleChanged(), this);
        this._containerStyleChanged();
    }

    _containerStyleChanged() {
        const node = this._container?.get_theme_node();
        if (!node)
            return;

        let changed = false;

        for (const [prop, key] of [
            ['_rowSpacing', 'spacing-rows'],
            ['_columnSpacing', 'spacing-columns'],
        ]) {
            const [found, length] = node.lookup_length(key, false);
            if (found && length !== this[prop]) {
                this[prop] = length;
                changed = true;
            }
        }

        if (changed)
            this.layout_changed();
    }

    /** [colSpan, rowSpan] ребёнка с учётом границ сетки. */
    _spans(container, child) {
        const meta = this.get_child_meta(container, child);
        let cols = 1;
        let rows = 1;

        if (meta) {
            cols = meta.column_span ?? 1;
            rows = meta.row_span ?? 1;
        }

        return [Math.clamp(cols, 1, this.nColumns), Math.max(1, rows)];
    }

    /** Размещение [{child, col, row, colSpan, rowSpan}], row-major. */
    _place(container) {
        const placed = [];
        const n = this.nColumns;
        const busy = new Map(); // ряд → занятые колонки

        const isFree = (row, col, rowSpan, colSpan) => {
            if (col + colSpan > n)
                return false;

            for (let r = row; r < row + rowSpan; r++) {
                const line = busy.get(r);
                if (!line)
                    continue;
                for (let c = col; c < col + colSpan; c++) {
                    if (line.includes(c))
                        return false;
                }
            }
            return true;
        };

        const occupy = (row, col, rowSpan, colSpan) => {
            for (let r = row; r < row + rowSpan; r++) {
                let line = busy.get(r);
                if (!line) {
                    line = [];
                    busy.set(r, line);
                }
                for (let c = col; c < col + colSpan; c++) {
                    if (!line.includes(c))
                        line.push(c);
                }
            }
        };

        // Дети в порядке сетки — в массиве, а не в итераторе: в свободную
        // ячейку можно подставить плитку, которая идёт позже (см. ниже).
        const pending = [];

        for (const child of container) {
            if (!child.visible || child === this._overlay)
                continue;
            pending.push(child);
        }

        let cursorRow = 0;
        let cursorCol = 0;
        let index = 0;
        let guardAll = 0;

        while (index < pending.length) {
            if (++guardAll > 10000)
                break;

            const child = pending[index];
            const [colSpan, rowSpan] = this._spans(container, child);

            let row = cursorRow;
            let col = cursorCol;
            let guard = 0;
            while (!isFree(row, col, rowSpan, colSpan)) {
                col++;
                if (col + colSpan > n) {
                    col = 0;
                    row++;
                }
                if (++guard > 10000)
                    break;
            }

            // Плитка не влезла в текущий ряд и уехала на следующий, а справа
            // осталась свободная ячейка: заполняем её первой следующей
            // полуширинной плиткой, иначе в ряду дыра. Так «Проводное» без
            // Bluetooth не оставляет пустого места перед медиа-тайлом.
            if (row > cursorRow) {
                let gapCol = cursorCol;

                while (gapCol < n && !isFree(cursorRow, gapCol, 1, 1))
                    gapCol++;

                // Непрерывный свободный отрезок от gapCol — в него и ищем
                // плитку (дальше в ряду могут быть занятые ячейки).
                let gapEnd = gapCol;
                while (gapEnd < n && isFree(cursorRow, gapEnd, 1, 1))
                    gapEnd++;

                const filler = this._gapFiller(container, pending, index + 1,
                    gapEnd - gapCol);

                if (filler !== -1) {
                    const [fillCols, fillRows] =
                        this._spans(container, pending[filler]);

                    occupy(cursorRow, gapCol, fillRows, fillCols);
                    placed.push({
                        child: pending[filler],
                        col: gapCol,
                        row: cursorRow,
                        colSpan: fillCols,
                        rowSpan: fillRows,
                    });

                    pending.splice(filler, 1);
                    cursorCol = gapCol + fillCols;
                    if (cursorCol >= n) {
                        cursorRow++;
                        cursorCol = 0;
                    }

                    // Текущую плитку раскладываем ещё раз — уже после зазора.
                    continue;
                }
            }

            occupy(row, col, rowSpan, colSpan);
            placed.push({child, col, row, colSpan, rowSpan});

            cursorRow = row;
            cursorCol = col + colSpan;
            if (cursorCol >= n) {
                cursorRow = row + 1;
                cursorCol = 0;
            }

            index++;
        }

        return placed;
    }

    /**
     * Индекс первого ребёнка после `from`, который целиком влезает в зазор
     * шириной `width` и занимает ровно один ряд: только такую плитку можно
     * подставить в свободную ячейку, не меняя высоту ряда. -1 — нет подходящей.
     */
    _gapFiller(container, pending, from, width) {
        if (width <= 0)
            return -1;

        for (let i = from; i < pending.length; i++) {
            const [colSpan, rowSpan] = this._spans(container, pending[i]);
            if (rowSpan === 1 && colSpan <= width)
                return i;
        }

        return -1;
    }

    _nRows(placed) {
        let rows = 0;
        for (const p of placed)
            rows = Math.max(rows, p.row + p.rowSpan);
        return rows;
    }

    _naturalHeight(child) {
        const [, nat] = child.get_preferred_height(-1);
        return nat;
    }

    /** Высоты рядов с учётом row-span: дефицит делится между рядами. */
    _rowHeights(placed, nRows) {
        const heights = new Array(nRows).fill(0);

        for (const p of placed) {
            if (p.rowSpan === 1) {
                heights[p.row] = Math.max(heights[p.row],
                    this._naturalHeight(p.child));
            }
        }

        for (let pass = 0; pass < 4; pass++) {
            let changed = false;
            for (const p of placed) {
                if (p.rowSpan === 1)
                    continue;

                let total = this._rowSpacing * (p.rowSpan - 1);
                for (let r = p.row; r < p.row + p.rowSpan; r++)
                    total += heights[r];

                const need = this._naturalHeight(p.child);
                if (need <= total)
                    continue;

                const extra = Math.ceil((need - total) / p.rowSpan);
                for (let r = p.row; r < p.row + p.rowSpan; r++)
                    heights[r] += extra;
                changed = true;
            }
            if (!changed)
                break;
        }

        return heights;
    }

    _preferredWidth(container) {
        let min = 0;
        let nat = 0;

        for (const child of container) {
            if (child === this._overlay)
                continue;

            const [colSpan] = this._spans(container, child);
            const [childMin, childNat] = child.get_preferred_width(-1);
            min = Math.max(min, Math.ceil(childMin / colSpan));
            nat = Math.max(nat, Math.ceil(childNat / colSpan));
        }

        return [min, nat];
    }

    vfunc_get_preferred_width(container, _forHeight) {
        const [min, nat] = this._preferredWidth(container);
        const spacing = (this.nColumns - 1) * this._columnSpacing;
        this._logDbg(`pref-width min=${min} nat=${nat} cols=${this.nColumns}` +
            ` gap=${this._columnSpacing}`);
        return [
            this.nColumns * min + spacing,
            this.nColumns * nat + spacing,
        ];
    }

    vfunc_get_preferred_height(container, _forWidth) {
        const placed = this._place(container);
        const nRows = this._nRows(placed);
        const [overlayMin, overlayNat] = this._overlay.get_preferred_height(-1);

        const heights = this._rowHeights(placed, nRows);
        let total = Math.max(0, nRows - 1) * this._rowSpacing;
        for (const h of heights)
            total += h;

        this._logDbg(`pref-height rows=${nRows} total=${total} ` +
            `overlay=${overlayNat} placed=${placed.length}`);

        return [overlayMin + total, overlayNat + total];
    }

    /** Отладочный лог: не чаще раза в секунду. */
    _logDbg(message) {
        const now = GLib.get_monotonic_time();
        if (this._lastLog && now - this._lastLog < 1000000)
            return;
        this._lastLog = now;
        console.log(`qs-control-center/layout: ${message}`);
    }

    vfunc_allocate(container, box) {
        this._logDbg(`alloc ${box.get_width()}x${box.get_height()}`);
        const placed = this._place(container);
        const nRows = this._nRows(placed);
        const heights = this._rowHeights(placed, nRows);

        const availWidth = box.get_width() -
            (this.nColumns - 1) * this._columnSpacing;
        const colWidth = Math.floor(availWidth / this.nColumns);

        const [, overlayHeight] = this._overlay.get_preferred_height(-1);
        this._overlay.allocate_available_size(0, 0,
            box.get_width(), box.get_height());

        // Верхние кромки рядов; ряды под открытым подменю сдвигаются вниз.
        const rowTop = new Array(nRows).fill(0);
        let shift = 0;
        for (let r = 0; r < nRows; r++) {
            rowTop[r] = box.y1 + shift;
            shift += heights[r] + this._rowSpacing;

            const menuOpen = placed.some(p =>
                p.row === r && p.child.menu?.actor.visible);
            if (menuOpen)
                shift += overlayHeight;
        }

        for (const p of placed) {
            const width = colWidth * p.colSpan +
                this._columnSpacing * (p.colSpan - 1);
            let height = this._rowSpacing * (p.rowSpan - 1);
            for (let r = p.row; r < p.row + p.rowSpan; r++)
                height += heights[r];

            const childBox = new Clutter.ActorBox();
            childBox.set_origin(
                box.x1 + p.col * (colWidth + this._columnSpacing),
                rowTop[p.row]);
            childBox.set_size(width, height);
            p.child.allocate(childBox);
        }
    }
});
