// Vesper Blur — логика расширения. Загрузчик (extension.js) импортирует этот
// файл с меткой времени в URL, поэтому GJS не отдаёт закэшированный модуль.
//
// Что делает: вешает Shell.BlurEffect (режим BACKGROUND) на панель, на фон
// поповеров (включая быстрые настройки) и на dash, если не активен
// dash-to-dock. Подробности о точках монтирования — в surfaces.js.
//
// Каждая поверхность включается отдельно и в своём try/catch: сбой на одной
// (например, изменился внутренний API панели) не оставляет расширение без
// размытия остальных и не переводит его в ERROR.

// Импорт surfaces.js с той же меткой, что и app.js: правки surfaces.js
// подхватываются переключением расширения, без перезахода в сессию.
const stamp = globalThis.__vesperBlurStamp ?? '0';
const {Surfaces} = await import(`./surfaces.js?v=${stamp}`);

const LOG_PREFIX = 'vesper-blur';

export class App {
    constructor(extension) {
        this._ext = extension;
        this._surfaces = null;
    }

    enable() {
        const log = msg => console.log(`${LOG_PREFIX}: ${msg}`);
        log(`enabled (v=${stamp})`);

        try {
            this._surfaces = new Surfaces(log);
            this._surfaces.enable();
        } catch (e) {
            // Surfaces внутри себя ловит ошибки по поверхностям; сюда попадает
            // только совсем неожиданное (например, не импортировался Shell).
            console.error(`${LOG_PREFIX}: ${e.message}\n${e.stack ?? ''}`);
            this._surfaces = null;
        }
    }

    disable() {
        try {
            this._surfaces?.disable();
        } catch (e) {
            console.error(`${LOG_PREFIX}: ${e.message}\n${e.stack ?? ''}`);
        }
        this._surfaces = null;
        console.log(`${LOG_PREFIX}: disabled`);
    }
}
