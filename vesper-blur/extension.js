// Vesper Blur — размытие поверхностей GNOME Shell 48 своим расширением.
//
// Этот файл — только загрузчик. Вся логика в app.js и surfaces.js; они
// импортируются с меткой времени в URL: GJS кэширует ESM-модули на процесс,
// и без этого `gnome-extensions disable/enable` запускал бы старый код
// (проверено в qs-control-center). Правка app.js/surfaces.js подхватывается
// переключением расширения, без перезапуска Shell; загрузчик меняется только
// при перезаходе в сессию.
//
// Код GNOME Shell (GPL) не копируется: только публичный API St/Clutter/Shell
// и экспортируемые классы resource:///org/gnome/shell/ui/*.js.

import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

export default class VesperBlurExtension extends Extension {
    async enable() {
        const stamp = String(Date.now());
        globalThis.__vesperBlurStamp = stamp;

        // Ошибка в app.js не должна переводить расширение в состояние ERROR:
        // из него disable/enable уже не выбирается, помогает только
        // перезаход в сессию. Ловим и логируем — тогда достаточно
        // переключить расширение ещё раз.
        try {
            const {App} = await import(`./app.js?v=${stamp}`);
            this._app = new App(this);
            await this._app.enable();
        } catch (e) {
            console.error(`vesper-blur: ${e.message}\n${e.stack ?? ''}`);
        }
    }

    disable() {
        try {
            this._app?.disable();
        } catch (e) {
            console.error(`vesper-blur: ${e.message}`);
        }
        this._app = null;
    }
}
