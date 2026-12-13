// media.js — медиа-тайл меню быстрых настроек (этап C).
//
// Данные берутся из штатного MprisSource/MprisPlayer
// (resource:///org/gnome/shell/ui/mpris.js, GNOME Shell 48): своего D-Bus-кода
// нет. Сигналы источника ('player-added' / 'player-removed') слушает app.js —
// он же решает, какого игрока показывать и когда тайл убирать; плитка
// показывает одного игрока и подписывается на его 'changed'.
//
// Вид: плитка — то же стекло, что у переключателей QS (класс quick-toggle даёт
// фон, радиус и высоту из темы kitty-glass-shell), подписи — quick-toggle-title
// / -subtitle, кнопки — кружки как у системных icon-button (класс icon-button)
// плюс message-media-control для :insensitive. Собственные классы cc-media-*
// задают размеры (36 px кружок, значок 20 px), отступы и один цвет — янтарный
// круг play; остальная палитра приходит из темы.
//
// Обложка — Gio.FileIcon в St.Icon: St грузит его асинхронно через свой кэш
// текстур, Shell не блокируется; при ошибке (нет файла, нет gvfs для http)
// показывается fallback_icon_name.
//
// GType уникален на загрузку: расширение перезагружается disable/enable, а
// GType нельзя зарегистрировать дважды (так же сделано в layout.js).

import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GObject from 'gi://GObject';
import Pango from 'gi://Pango';
import St from 'gi://St';

const stamp = globalThis.__qsCcStamp ?? '0';

// Заглушка обложки: плееры без mpris:artUrl и битые ссылки.
const COVER_FALLBACK_ICON = 'audio-x-generic-symbolic';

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

        // Обложка слева, как в Control Center: название и кнопки справа.
        this._cover = new St.Icon({
            style_class: 'cc-media-cover',
            fallback_icon_name: COVER_FALLBACK_ICON,
            y_align: Clutter.ActorAlign.CENTER,
        });
        this.add_child(this._cover);

        const content = new St.BoxLayout({
            style_class: 'cc-media-content',
            orientation: Clutter.Orientation.VERTICAL,
            x_expand: true,
            // FILL, а не CENTER: контент занимает всю высоту тайла (он 2×2),
            // поэтому ряд кнопок с y_expand прижимается к низу (см. controls).
            y_align: Clutter.ActorAlign.FILL,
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

        const controls = new St.BoxLayout({
            style_class: 'cc-media-controls',
            orientation: Clutter.Orientation.HORIZONTAL,
            x_align: Clutter.ActorAlign.START,
            y_align: Clutter.ActorAlign.END,
            // Забирает остаток высоты контента (над ним только подписи), а
            // y_align END опускает ряд кнопок к низу тайла.
            y_expand: true,
        });
        content.add_child(controls);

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
    }

    /**
     * Кнопка-значок без подписи: круглый фон, hover и :insensitive — из темы
     * (icon-button + message-media-control), размеры кружка и значка — из
     * stylesheet.css (cc-media-button / -icon).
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

        this._player?.disconnectObject(this);
        this._player = player ?? null;

        if (this._player)
            this._player.connectObject('changed', () => this._sync(), this);

        this._sync();
    }

    _sync() {
        const player = this._player;

        if (!player) {
            this.visible = false;
            return;
        }

        this.visible = true;

        const title = player.trackTitle ?? '';
        const artists = Array.isArray(player.trackArtists)
            ? player.trackArtists.join(', ')
            : '';

        this._title.text = title;
        this._artists.text = artists;
        this._artists.visible = artists !== '';
        this._updateCover(player.trackCoverUrl);

        const playing = player.status === 'Playing';
        this._playIcon.icon_name = playing
            ? 'media-playback-pause-symbolic'
            : 'media-playback-start-symbolic';
        this._playButton.accessible_name = playing ? 'Пауза' : 'Воспроизвести';

        // Вперёд/назад плеер разрешает не всегда: кнопка гаснет,
        // :insensitive рисует тема (как у message-media-control в Shell).
        this._prevButton.reactive = !!player.canGoPrevious;
        this._nextButton.reactive = !!player.canGoNext;
    }

    _updateCover(url) {
        let gicon = null;

        if (url) {
            try {
                gicon = new Gio.FileIcon({
                    file: Gio.File.new_for_uri(url),
                });
            } catch (e) {
                gicon = null;
            }
        }

        // null — St.Icon покажет fallback_icon_name.
        this._cover.gicon = gicon;
    }
});
