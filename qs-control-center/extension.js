// Quick Settings Control Center — быстрые настройки GNOME Shell 48 в духе
// Control Center: собственный layout с row-span (высокий медиа-тайл),
// круглые icon-only кнопки, плитки-карточки.
//
// Этап A: скелет. Расширение только помечает сетку QS классом, чтобы было
// видно, что стили и код поднялись. Раскладка и медиа-тайл — следующие этапы.
//
// Файлы Shell (GPL) не копируются: используется публичный API
// St/Clutter/Gio и `resource:///org/gnome/shell/ui/…`.

import * as Main from 'resource:///org/gnome/shell/ui/main.js';

import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const LOG_PREFIX = 'qs-control-center';

export default class QsControlCenterExtension extends Extension {
    enable() {
        // Меню быстрых настроек создаётся вместе с панелью, так что к моменту
        // enable() оно уже есть. Если нет — расширение тихо ждёт следующей
        // активации: ломать панель нечем.
        this._menu = Main.panel.statusArea.quickSettings?.menu ?? null;
        this._grid = this._menu?._grid ?? null;

        if (!this._grid) {
            console.warn(`${LOG_PREFIX}: сетка QS не найдена, ничего не делаю`);
            return;
        }

        this._grid.add_style_class_name('cc-grid');
        console.log(`${LOG_PREFIX}: enabled`);
    }

    disable() {
        this._grid?.remove_style_class_name('cc-grid');
        this._grid = null;
        this._menu = null;
        console.log(`${LOG_PREFIX}: disabled`);
    }
}
