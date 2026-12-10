// Quick Settings Control Center — быстрые настройки GNOME Shell 48 в духе
// Control Center: свой layout с row-span (высокий медиа-тайл), круглые
// icon-only кнопки, плитки-карточки.
//
// Этот файл — только загрузчик. Вся логика в app.js (и layout.js); они
// импортируются с меткой времени в URL: GJS кэширует ESM-модули на процесс,
// и без этого `gnome-extensions disable/enable` запускал бы старый код
// (проверено). Правка app.js/layout.js подхватывается переключением
// расширения, без перезапуска Shell; загрузчик меняется только при
// перезаходе в сессию.
//
// Код GNOME Shell (GPL) не копируется: только публичный API St/Clutter/Gio
// и экспортируемые классы resource:///org/gnome/shell/ui/quickSettings.js.

import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

export default class QsControlCenterExtension extends Extension {
    async enable() {
        const stamp = String(Date.now());
        globalThis.__qsCcStamp = stamp;

        const {App} = await import(`./app.js?v=${stamp}`);
        this._app = new App(this);
        await this._app.enable();
    }

    disable() {
        this._app?.disable();
        this._app = null;
    }
}
