// media.js — медиа-тайл меню быстрых настроек (этап C, вид по мокапу v3).
//
// Данные берутся из штатного MprisSource/MprisPlayer
// (resource:///org/gnome/shell/ui/mpris.js, GNOME Shell 48): своего
// D-Bus-прокси плеера нет. Сигналы источника ('player-added' /
// 'player-removed') слушает app.js — он же решает, какого игрока показывать и
// когда тайл убирать; плитка показывает одного игрока и подписывается на его
// 'changed'.
//
// У MprisPlayer в Shell 48 нет ни позиции, ни длины трека (проверено по
// mpris.js в libshell-16.so: только canPlay/status/trackArtists/trackTitle/
// trackCoverUrl/canGoNext/canGoPrevious и сигнал changed). Длина берётся из
// Metadata['mpris:length'] (прокси плеера, в микросекундах), позиция —
// Properties.Get('Position') того же MPRIS-объекта: Position не приходит в
// PropertiesChanged, поэтому пока тайл видим и трек играет, опрашивается
// таймером раз в секунду; в disable()/destroy() таймер снимается.
//
// Вид: одна строка во всю ширину (2 колонки × 1 ряд, 102 px):
// обложка 78 px слева по центру | название/исполнитель/прогресс 5 px с
// временами `1:24` / `4:32` | кнопки 36/48/36 справа (play — янтарный круг).
// Фон, радиус и подписи — из темы (+ классы quick-toggle), собственные классы
// cc-media-* задают геометрию и палитру Vesper.
//
// Обложка — Gio.FileIcon в St.Icon: St грузит его асинхронно через свой кэш
// текстур, Shell не блокируется; при ошибке (нет файла, нет gvfs для http)
// показывается fallback_icon_name.
//
// GType уникален на загрузку: расширение перезагружается disable/enable, а
// GType нельзя зарегистрировать дважды (так же сделано в layout.js).

import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import GObject from 'gi://GObject';
import Pango from 'gi://Pango';
import St from 'gi://St';

const stamp = globalThis.__qsCcStamp ?? '0';

// Заглушка обложки: плееры без mpris:artUrl и битые ссылки.
const COVER_FALLBACK_ICON = 'audio-x-generic-symbolic';
const MPRIS_OBJECT_PATH = '/org/mpris/MediaPlayer2';
const MPRIS_PLAYER_IFACE = 'org.mpris.MediaPlayer2.Player';
const POSITION_POLL_MS = 1000;

/**
 * Файл обложки на хосте по пути из file://-URI.
 *
 * Flatpak-приложение (например, Chromium) пишет mpris:artUrl в свой
 * приватный /tmp: в Metadata приходит file:///tmp/.org.chromium.Chromium.XXXX,
 * а на хосте такого файла нет. На хосте приватный /tmp приложения лежит в
 * $XDG_RUNTIME_DIR/.flatpak/<app-id>/tmp (Flatpak 1.16; проверено на
 * Chromium 159 org.chromium.Chromium), поэтому ищем тот же относительный
 * путь в tmp запущенных Flatpak-приложений. Права песочницы не расширяются,
 * работает для любого Flatpak-плеера. null — файла нет (будет заглушка).
 *
 * @param {string} path абсолютный путь из file://-URI
 * @returns {string|null}
 */
function resolveCoverPath(path) {
    if (GLib.file_test(path, GLib.FileTest.IS_REGULAR))
        return path;

    if (!path.startsWith('/tmp/'))
        return null;

    const rel = path.slice('/tmp/'.length);
    const runtimeDir = GLib.get_user_runtime_dir();
    if (!rel || !runtimeDir)
        return null;

    let enumerator = null;

    try {
        enumerator = Gio.File.new_for_path(`${runtimeDir}/.flatpak`)
            .enumerate_children('standard::name,standard::type',
                Gio.FileQueryInfoFlags.NONE, null);

        let info;
        while ((info = enumerator.next_file(null))) {
            if (info.get_file_type() !== Gio.FileType.DIRECTORY)
                continue;

            const candidate =
                `${runtimeDir}/.flatpak/${info.get_name()}/tmp/${rel}`;
            if (GLib.file_test(candidate, GLib.FileTest.IS_REGULAR))
                return candidate;
        }
    } catch (e) {
        // Нет каталога .flatpak (Flatpak не установлен) — обложки нет.
    } finally {
        try {
            enumerator?.close(null);
        } catch (e) {
            // Перечислитель уже закрыт/не создан — не важно.
        }
    }

    return null;
}

/**
 * Локация обложки для Gio.FileIcon: путь к реальному файлу, исходный URI
 * (http/https грузит gvfs) или null, если file://-файла нет.
 *
 * @param {string} url mpris:artUrl
 * @returns {string|null}
 */
function resolveCoverLocation(url) {
    let file;

    try {
        file = Gio.File.new_for_uri(url);
    } catch (e) {
        return null;
    }

    const path = file.get_path();
    if (!path)
        return url;

    return resolveCoverPath(path);
}

/** Секунды → `M:SS` (как на мокапе: `1:24`, `4:32`). */
function formatTime(seconds) {
    if (!Number.isFinite(seconds) || seconds < 0)
        seconds = 0;

    const total = Math.floor(seconds);
    const minutes = Math.floor(total / 60);
    const secs = total % 60;
    return `${minutes}:${String(secs).padStart(2, '0')}`;
}

export const CcMediaTile = GObject.registerClass({
    GTypeName: `QsCcMediaTile_${stamp}`,
}, class CcMediaTile extends St.BoxLayout {
    _init() {
        super._init({
            // quick-toggle — стеклянная плитка темы (фон, радиус, высота).
            style_class: 'cc-media-tile quick-toggle',
            orientation: Clutter.Orientation.HORIZONTAL,
            x_expand: true,
            // Отступы между детьми — только CSS (spacing в stylesheet.css):
            // у St.BoxLayout в Shell 48 нет JS-свойства spacing, есть лишь
            // orientation/vertical (St-16.gir), иначе "No property spacing".
        });

        this._player = null;
        this._timerId = 0;
        this._generation = 0;
        // Ключ трека (title + исполнители): при его смене позиция сбрасывается.
        this._trackKey = null;
        this._duration = 0;
        this._position = 0;
        // Запрос Position асинхронен: пока ответ не пришёл, второй не шлём;
        // requestId отличает ответ от запросов прошлого игрока/поколения.
        this._positionPending = false;
        this._positionRequestId = 0;
        // Что сейчас показано на обложке: key трека, исходный URL и
        // найденная локация файла. Нужны, чтобы не дёргать St.Icon без
        // причины (см. _updateCover).
        this._coverSourceUrl = null;
        this._coverUrl = null;
        this._coverTrackKey = null;

        // Обложка 78 px слева, по центру высоты. Два слоя: сзади St.Icon
        // (заглушка/иконка), поверх него St.Widget с фоном — локальный файл
        // рисуется background-image + background-size: cover (см.
        // stylesheet.css), поэтому превью 16:9 обрезается по центру, а не
        // жмётся в квадрат, как Gio.FileIcon в St.Icon. Если файл битый и
        // фон не отрисовался, сквозь него виден слой с заглушкой.
        this._coverIcon = new St.Icon({
            style_class: 'cc-media-cover-icon',
            fallback_icon_name: COVER_FALLBACK_ICON,
            x_expand: true,
            y_expand: true,
        });
        this._coverImage = new St.Widget({
            style_class: 'cc-media-cover-image',
            x_expand: true,
            y_expand: true,
            // background-size: cover рисует картинку шире слота (16:9 →
            // 139×78) и сам её не обрезает — клипуем по аллокации 78×78.
            clip_to_allocation: true,
        });
        this._cover = new St.Widget({
            style_class: 'cc-media-cover',
            layout_manager: new Clutter.BinLayout(),
            y_align: Clutter.ActorAlign.CENTER,
        });
        this._cover.add_child(this._coverIcon);
        this._cover.add_child(this._coverImage);
        this.add_child(this._cover);

        // Центральная колонка: название, исполнитель, прогресс, времена.
        const content = new St.BoxLayout({
            style_class: 'cc-media-content',
            orientation: Clutter.Orientation.VERTICAL,
            x_expand: true,
            y_align: Clutter.ActorAlign.CENTER,
        });
        this.add_child(content);

        this._title = new St.Label({
            style_class: 'cc-media-title quick-toggle-title',
            x_expand: true,
            x_align: Clutter.ActorAlign.START,
        });
        this._title.clutter_text.ellipsize = Pango.EllipsizeMode.END;
        content.add_child(this._title);

        this._artists = new St.Label({
            style_class: 'cc-media-artist quick-toggle-subtitle',
            x_expand: true,
            x_align: Clutter.ActorAlign.START,
        });
        this._artists.clutter_text.ellipsize = Pango.EllipsizeMode.END;
        content.add_child(this._artists);

        // Прогресс 5 px: дорожка тянется на ширину колонки, заливка — по доле
        // позиции; ширину заливки ставит _updateProgress() (CSS style).
        this._progressTrack = new St.BoxLayout({
            style_class: 'cc-media-progress-track',
            orientation: Clutter.Orientation.HORIZONTAL,
            x_expand: true,
        });
        this._progressFill = new St.Widget({
            style_class: 'cc-media-progress-fill',
            y_expand: true,
        });
        this._progressTrack.add_child(this._progressFill);
        this._progressTrack.connect('notify::width',
            () => this._updateProgress());
        content.add_child(this._progressTrack);

        // Времена: слева прошло, справа длительность.
        const times = new St.BoxLayout({
            style_class: 'cc-media-times',
            orientation: Clutter.Orientation.HORIZONTAL,
            x_expand: true,
        });
        this._elapsedLabel = new St.Label({
            style_class: 'cc-media-time cc-media-elapsed',
            text: '0:00',
            x_expand: true,
            x_align: Clutter.ActorAlign.START,
        });
        this._durationLabel = new St.Label({
            style_class: 'cc-media-time cc-media-duration',
            text: '0:00',
            x_align: Clutter.ActorAlign.END,
        });
        times.add_child(this._elapsedLabel);
        times.add_child(this._durationLabel);
        content.add_child(times);

        // Кнопки 36/48/36 справа, по центру высоты тайла.
        const controls = new St.BoxLayout({
            style_class: 'cc-media-controls',
            orientation: Clutter.Orientation.HORIZONTAL,
            y_align: Clutter.ActorAlign.CENTER,
        });
        this.add_child(controls);

        this._prevButton = this._addButton(controls,
            'media-skip-backward-symbolic', 'Предыдущий трек',
            () => this._player?.previous());
        this._playButton = this._addButton(controls,
            'media-playback-start-symbolic', 'Воспроизвести',
            () => this._player?.playPause());
        this._playButton.add_style_class_name('cc-media-play');
        this._nextButton = this._addButton(controls,
            'media-skip-forward-symbolic', 'Следующий трек',
            () => this._player?.next());

        this._playIcon = this._playButton.child;

        // Позицию опрашиваем только пока тайл на сцене и трек играет.
        this.connect('notify::mapped', () => this._syncPositionPolicy());
        this.connect('destroy', () => {
            this._stopTimer();
            this._generation++;
            this._player?.disconnectObject(this);
            this._player = null;
        });
    }

    /**
     * Кнопка-значок без подписи: круглый фон, hover и :insensitive — из темы
     * (icon-button + message-media-control), размеры кружка и значка — из
     * stylesheet.css (cc-media-button / -icon, у play свои 48 px).
     */
    _addButton(parent, iconName, accessibleName, callback) {
        const button = new St.Button({
            style_class: 'cc-media-button message-media-control icon-button',
            child: new St.Icon({
                style_class: 'cc-media-button-icon',
                icon_name: iconName,
            }),
            can_focus: true,
            accessible_name: accessibleName,
        });

        button.connect('clicked', callback);
        parent.add_child(button);
        return button;
    }

    get player() {
        return this._player;
    }

    /**
     * Показать другого игрока (или null, если играть больше нечему).
     * @param {MprisPlayer|null} player
     */
    setPlayer(player) {
        if (this._player === player) {
            this._sync();
            return;
        }

        this._stopTimer();
        this._generation++;
        // Ответ Position от прошлого игрока не должен сбросить флаг нового.
        this._positionPending = false;
        this._positionRequestId++;
        this._player?.disconnectObject(this);
        this._player = player ?? null;
        this._duration = 0;
        this._position = 0;
        this._trackKey = null;
        // Новый игрок — своя обложка: не наследуем «последнюю» от прошлого.
        this._coverTrackKey = null;
        this._coverSourceUrl = null;

        if (this._player)
            this._player.connectObject('changed', () => this._sync(), this);

        this._sync();
    }

    _sync() {
        const player = this._player;

        if (!player) {
            this.visible = false;
            this._stopTimer();
            return;
        }

        this.visible = true;
        // 'changed' приходит и при смене трека: старые ответы Position
        // (запрошенные до неё) должны быть отброшены.
        this._generation++;

        const title = player.trackTitle ?? '';
        const artists = Array.isArray(player.trackArtists)
            ? player.trackArtists.join(', ')
            : '';
        // Ключ трека: title + исполнители. trackid у Firefox постоянный,
        // поэтому по нему смену трека не отследить.
        const trackKey = `${title}\u0000${artists}`;
        // Смена трека у того же плеера — позиция прошлого трека не годится;
        // пересчёт отображения сделает _updateLength → _updateProgress ниже.
        if (trackKey !== this._trackKey) {
            this._trackKey = trackKey;
            this._position = 0;
        }

        this._title.text = title;
        this._artists.text = artists;
        this._artists.visible = artists !== '';
        this._updateCover(player.trackCoverUrl, trackKey);

        const playing = player.status === 'Playing';
        this._playIcon.icon_name = playing
            ? 'media-playback-pause-symbolic'
            : 'media-playback-start-symbolic';
        this._playButton.accessible_name = playing ? 'Пауза' : 'Воспроизвести';

        // Вперёд/назад плеер разрешает не всегда: кнопка гаснет,
        // :insensitive рисует тема (как у message-media-control в Shell).
        this._prevButton.reactive = !!player.canGoPrevious;
        this._nextButton.reactive = !!player.canGoNext;

        this._updateLength(player);
        this._syncPositionPolicy();
    }

    _updateCover(url, trackKey) {
        // Firefox (и не только) шлёт PropertiesChanged с Metadata без
        // mpris:artUrl при смене Rate/PlaybackStatus того же трека: если
        // слепо ставить gicon = null, обложка «мигает» — появляется и
        // пропадает до следующего Metadata с artUrl. Пока трек тот же,
        // отсутствие URL трактуем как «обложку не менять».
        if (!url && trackKey === this._coverTrackKey)
            return;

        this._coverTrackKey = trackKey;

        // Тот же URL (повторный 'changed' без смены обложки) — не трогаем
        // St.Icon: он сбрасывает текстуру и грузит её заново даже для
        // нового Gio.FileIcon с тем же путём. Если в прошлый раз файл не
        // нашли (_coverUrl пуст), пробуем снова — вдруг уже появился.
        if (url && url === this._coverSourceUrl && this._coverUrl)
            return;

        this._coverSourceUrl = url ?? null;

        const location = url ? resolveCoverLocation(url) : null;

        // Та же локация — так же не трогаем St.Icon (сравниваем уже
        // найденный путь: у Flatpak-плеера он /run/..., а не /tmp/...).
        if (location === this._coverUrl)
            return;

        this._coverUrl = location;

        if (location && location.startsWith('/')) {
            // Локальный файл — фон 78×78 с background-size: cover из
            // stylesheet.css: 16:9-превью YouTube (Chromium) обрезается по
            // центру, пропорции сохраняются.
            let uri = null;

            try {
                uri = Gio.File.new_for_path(location).get_uri();
            } catch (e) {
                uri = null;
            }

            if (uri) {
                this._coverImage.style = 'background-image: url("' +
                    uri.replace(/"/g, '%22').replace(/[\r\n]/g, '') + '");';
                // Слой с заглушкой остаётся под фоном: если файл битый и
                // не декодируется, слот не пустой, а показывает
                // fallback_icon_name.
                this._coverIcon.gicon = null;
                return;
            }
        }

        // http(s) — как раньше через Gio.FileIcon; нет обложки — заглушка
        // (fallback_icon_name у St.Icon).
        this._coverImage.style = '';

        let gicon = null;

        if (location) {
            try {
                gicon = new Gio.FileIcon({
                    file: Gio.File.new_for_uri(location),
                });
            } catch (e) {
                gicon = null;
            }
        }

        this._coverIcon.gicon = gicon;
    }

    /** Длительность трека из Metadata['mpris:length'] (микросекунды). */
    _updateLength(player) {
        let lengthUs = 0;

        try {
            // У MprisPlayer Shell 48 прокси плеера приватный, но это
            // единственный носитель Metadata; нет прокси — прогресс без длины.
            const metadata = player._playerProxy?.Metadata;
            const variant = metadata?.['mpris:length'];
            if (variant && typeof variant.deepUnpack === 'function')
                lengthUs = variant.deepUnpack();
            else if (variant != null)
                lengthUs = variant;
        } catch (e) {
            lengthUs = 0;
        }

        const seconds = Number(lengthUs) / 1e6;
        this._duration = Number.isFinite(seconds) && seconds > 0 ? seconds : 0;
        this._updateProgress();
    }

    /** Таймер позиции — только видимый тайл и только Playing. */
    _syncPositionPolicy() {
        const player = this._player;
        const playing = !!player && player.status === 'Playing';

        if (player && this.mapped && playing) {
            this._startTimer();
            this._fetchPosition();
        } else {
            this._stopTimer();
            if (player && this.mapped)
                this._fetchPosition();
        }
    }

    _startTimer() {
        if (this._timerId || !this._player)
            return;

        this._timerId = GLib.timeout_add(GLib.PRIORITY_DEFAULT,
            POSITION_POLL_MS, () => {
                if (!this._player) {
                    this._timerId = 0;
                    return GLib.SOURCE_REMOVE;
                }
                this._fetchPosition();
                return GLib.SOURCE_CONTINUE;
            });
    }

    _stopTimer() {
        if (!this._timerId)
            return;

        GLib.source_remove(this._timerId);
        this._timerId = 0;
    }

    /**
     * Position нет в интерфейсе Shell-прокси MprisPlayer и он не приходит в
     * PropertiesChanged, поэтому читаем его Properties.Get асинхронно.
     */
    _fetchPosition() {
        const player = this._player;
        if (!player || this._positionPending)
            return;

        const proxy = player._playerProxy;
        const busName = player._busName ?? proxy?.g_name ??
            proxy?.g_name_owner;
        if (!busName)
            return;

        const generation = this._generation;
        // Запрос в полёте один: флаг снимает только ответ на него (тот же
        // requestId), иначе поздний ответ старого игрока снял бы новый.
        const requestId = ++this._positionRequestId;
        this._positionPending = true;

        try {
            Gio.DBus.session.call(
                busName,
                MPRIS_OBJECT_PATH,
                'org.freedesktop.DBus.Properties',
                'Get',
                new GLib.Variant('(ss)', [MPRIS_PLAYER_IFACE, 'Position']),
                new GLib.VariantType('(v)'),
                Gio.DBusCallFlags.NONE,
                -1,
                null,
                (connection, result) => {
                    if (requestId === this._positionRequestId)
                        this._positionPending = false;
                    if (generation !== this._generation)
                        return;

                    let value;
                    try {
                        const reply = connection.call_finish(result);
                        value = reply &&
                            typeof reply.recursiveUnpack === 'function'
                            ? reply.recursiveUnpack()
                            : reply;
                    } catch (e) {
                        // Плеер не отдал Position (или исчез) — не падаем.
                        return;
                    }

                    if (Array.isArray(value))
                        value = value[0];
                    if (value && typeof value.recursiveUnpack === 'function')
                        value = value.recursiveUnpack();

                    const seconds = Number(value) / 1e6;
                    if (!Number.isFinite(seconds) || seconds < 0)
                        return;

                    this._setPosition(seconds);
                });
        } catch (e) {
            // Нет сессионной шины/объект уже уничтожен — просто без позиции.
            if (requestId === this._positionRequestId)
                this._positionPending = false;
        }
    }

    _setPosition(seconds) {
        if (this._duration > 0)
            seconds = Math.min(seconds, this._duration);

        this._position = Math.max(0, seconds);
        this._updateProgress();
    }

    _updateProgress() {
        const duration = this._duration;
        const shown = duration > 0
            ? Math.min(this._position, duration)
            : this._position;
        const fraction = duration > 0
            ? Math.min(1, Math.max(0, shown / duration))
            : 0;

        const trackWidth = this._progressTrack.width || 0;
        const fillWidth = Math.round(trackWidth * fraction);
        this._progressFill.style = `width: ${fillWidth}px;`;

        this._elapsedLabel.text = formatTime(shown);
        this._durationLabel.text = duration > 0 ? formatTime(duration) : '0:00';
    }
});
