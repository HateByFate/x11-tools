#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Единый источник цветов темы -> конфиги kitty, GTK, Qt, Firefox и Telegram.

Читает theme/tokens.toml и приводит к нему:
  ~/.config/kitty/theme.conf          (+ include в kitty.conf, opacity)
  ~/.config/gtk-4.0/gtk.css           (@define-color, старая сине-серая рампа,
                                       блок @theme:begin: прозрачность, контурный
                                       свет и переходы из [alpha]/[rim]/[motion])
  ~/.config/gtk-4.0/fluent-dark.css   (перекраска рампы)
  ~/.config/gtk-3.0/gtk.css           (перекраска рампы)
  ~/.config/qt5ct/colors/Vesper.conf  (+ color_scheme_path в qt5ct.conf)
  ~/.config/qt6ct/colors/Vesper.conf  (+ qt6ct.conf, если его нет)
  ~/.mozilla/firefox/<профиль>/chrome/vesper-palette.css (+ @import)
  ~/.cache/vesper-tdesktop-palette/Vesper.tdesktop-palette
                                       (палитра Telegram Desktop)

GNOME Shell-тему (kitty-glass-shell) не правит: она уже в палитре #101010,
генератор только проверяет, что панель и акцент не разъехались с токенами.

Запуск:
  python3 theme/gen.py            # сухой прогон: что и на сколько изменится
  python3 theme/gen.py --apply    # записать (с бэкапами)
  python3 theme/gen.py --check    # код 1, если файлы разошлись с токенами
"""

import argparse
import difflib
import fnmatch
import json
import os
import re
import shutil
import sys
import tempfile
import time
from pathlib import Path

try:
    import tomllib
except ModuleNotFoundError:  # pragma: no cover - Python < 3.11
    sys.exit("нужен Python 3.11+ (tomllib)")

HOME = Path.home()
ROOT = Path(__file__).resolve().parent
TOKENS_PATH = ROOT / "tokens.toml"
BACKUP_ROOT = Path.home() / ".cache" / "x11-theme-backups"

KITTY_DIR = HOME / ".config" / "kitty"
KITTY_CONF = KITTY_DIR / "kitty.conf"
KITTY_THEME = KITTY_DIR / "theme.conf"

GTK4_DIR = HOME / ".config" / "gtk-4.0"
GTK4_CSS = GTK4_DIR / "gtk.css"
GTK4_THEME = GTK4_DIR / "fluent-dark.css"

GTK3_CSS = HOME / ".config" / "gtk-3.0" / "gtk.css"

QT5_DIR = HOME / ".config" / "qt5ct"
QT5_CONF = QT5_DIR / "qt5ct.conf"
QT5_COLOR = QT5_DIR / "colors" / "Vesper.conf"

QT6_DIR = HOME / ".config" / "qt6ct"
QT6_CONF = QT6_DIR / "qt6ct.conf"
QT6_COLOR = QT6_DIR / "colors" / "Vesper.conf"

DEFINE_RE = re.compile(
    r"^(@define-color\s+)([A-Za-z0-9_\-]+)(\s+)([^;\n]+)(;)", re.MULTILINE
)
HEX_RE = re.compile(r"#([0-9a-fA-F]{6})\b")
HEX6_RE = re.compile(r"^#([0-9a-fA-F]{6})$")
CALL_RE = re.compile(r"^([a-zA-Z-]+)\((.*)\)$")

# Маркеры генерируемого блока в ~/.config/gtk-4.0/gtk.css.
REGION_BEGIN = "/* @theme:begin"
REGION_END = "/* @theme:end */"

# Маркеры блока в shell-теме (правится в конце файла, перекрывает тему).
SHELL_BEGIN = "/* @theme:shell-begin"
SHELL_END = "/* @theme:shell-end */"

# Палитра Telegram Desktop: ключи восстановлены из установленного клиента
# (в исходниках шаблон не лежит текстом; strings + фильтр по семьям — X-2b).
# Здесь только состав: 494 ключа основного набора + 83 дополнительных.
# Цвета задают правила [telegram.rules] в tokens.toml.
TDESKTOP_KEYS = """
activeButtonBg activeButtonBgOver activeButtonBgRipple activeButtonFg
activeButtonFgOver activeButtonSecondaryFg activeButtonSecondaryFgOver
activeLineFg
attentionButtonBgOver attentionButtonBgRipple attentionButtonFg
attentionButtonFgOver
botKbBg botKbDangerBg botKbDownBg botKbInlineDangerBg botKbInlinePrimaryBg
botKbInlineSuccessBg botKbPrimaryBg botKbSuccessBg
boxBg boxDividerBg boxDividerFg boxSearchBg boxTextFg boxTitleAdditionalFg
boxTitleCloseFg boxTitleCloseFgOver boxTitleFg
callAnswerBg callAnswerRipple callArrowFg callArrowMissedFg callBarBg callBarFg
callBarMuteRipple callBg callHangupBg callHangupRipple callIconActiveRipple
callIconBg callIconBgActive callIconFg callIconFgActive callMuteRipple
callNameFg callStatusFg
cancelIconFg cancelIconFgOver
checkboxFg
contactsBg contactsBgOver contactsNameFg contactsStatusFg contactsStatusFgOver
creditsBg2 creditsFg currencyFg
dialogsArchiveFg dialogsArchiveFgOver
dialogsBg dialogsBgActive dialogsBgOver
dialogsChatIconFg dialogsChatIconFgActive dialogsChatIconFgOver
dialogsDateFg dialogsDateFgActive dialogsDateFgOver
dialogsDraftFg dialogsDraftFgActive dialogsDraftFgOver
dialogsMentionIconFg
dialogsMenuIconFg dialogsMenuIconFgOver
dialogsNameFg dialogsNameFgActive dialogsNameFgOver
dialogsOnlineBadgeFg dialogsOnlineBadgeFgActive
dialogsPollIconFg
dialogsReactionIconFg
dialogsRippleBg dialogsRippleBgActive
dialogsScamFg dialogsScamFgActive dialogsScamFgOver
dialogsSendingIconFg dialogsSendingIconFgActive dialogsSendingIconFgOver
dialogsSentIconFg dialogsSentIconFgActive dialogsSentIconFgOver
dialogsTextFg dialogsTextFgActive dialogsTextFgOver dialogsTextFgServiceActive
dialogsTextFgServiceOver
dialogsUnreadBg dialogsUnreadBgActive dialogsUnreadBgMutedActive
dialogsUnreadBgMutedOver dialogsUnreadBgOver
dialogsUnreadFg dialogsUnreadFgActive dialogsUnreadFgOver
dialogsVerifiedIconBg dialogsVerifiedIconBgActive dialogsVerifiedIconBgOver
dialogsVerifiedIconFg dialogsVerifiedIconFgActive dialogsVerifiedIconFgOver
emojiIconFg emojiPanBg emojiPanHeaderBg emojiPanHeaderFg emojiSubIconFgActive
filterInputActiveBg filterInputBorderFg filterInputInactiveBg
groupCallActiveFg groupCallBg groupCallIconFg groupCallLeaveBg
groupCallLeaveBgRipple groupCallMemberActiveIcon groupCallMemberInactiveIcon
groupCallMemberMutedIcon groupCallMembersBg groupCallMembersBgOver
groupCallMembersBgRipple groupCallMembersFg groupCallMenuBg groupCallMenuBgOver
groupCallMenuBgRipple groupCallVideoSubTextFg groupCallVideoTextFg
historyCallArrowInFg historyCallArrowInFgSelected historyCallArrowMissedInFg
historyCallArrowOutFg historyCallArrowOutFgSelected
historyComposeAreaBg historyComposeAreaFg
historyComposeButtonBg historyComposeButtonBgOver historyComposeButtonBgRipple
historyComposeIconFg historyComposeIconFgOver
historyFileInIconFg historyFileInIconFgSelected historyFileInRadialFg
historyFileInRadialFgSelected historyFileNameInFg historyFileNameInFgSelected
historyFileNameOutFg historyFileNameOutFgSelected historyFileOutIconFg
historyFileOutIconFgSelected historyFileOutRadialFg historyFileThumbIconFg
historyFileThumbRadialFg
historyForwardChooseBg historyForwardChooseFg
historyLinkInFg historyLinkInFgSelected historyLinkOutFg historyLinkOutFgSelected
historyOutIconFg historyOutIconFgSelected
historyPeer1NameFg historyPeer1NameFgSelected historyPeer1UserpicBg
historyPeer1UserpicBg2
historyPeer2NameFg historyPeer2NameFgSelected historyPeer2UserpicBg
historyPeer2UserpicBg2
historyPeer3NameFg historyPeer3NameFgSelected historyPeer3UserpicBg
historyPeer3UserpicBg2
historyPeer4NameFg historyPeer4NameFgSelected historyPeer4UserpicBg
historyPeer4UserpicBg2
historyPeer5NameFg historyPeer5NameFgSelected historyPeer5UserpicBg
historyPeer5UserpicBg2
historyPeer6NameFg historyPeer6NameFgSelected historyPeer6UserpicBg
historyPeer6UserpicBg2
historyPeer7NameFg historyPeer7NameFgSelected historyPeer7UserpicBg
historyPeer7UserpicBg2
historyPeer8NameFg historyPeer8NameFgSelected historyPeer8UserpicBg
historyPeer8UserpicBg2
historyPeerArchiveUserpicBg historyPeerSavedMessagesBg
historyPeerSavedMessagesBg2 historyPeerUserpicFg
historyPinnedBg
historyReplyBg historyReplyCancelFg historyReplyCancelFgOver historyReplyIconFg
historyScrollBarBg historyScrollBarBgOver historyScrollBg historyScrollBgOver
historySendIconFg historySendIconFgOver historySendingInIconFg
historySendingInvertedIconFg historySendingOutIconFg
historyTextInFg historyTextInFgSelected historyTextOutFg historyTextOutFgSelected
historyToDownBg historyToDownBgOver historyToDownBgRipple historyToDownFg
historyToDownFgOver historyToDownShadow
historyUnreadBarBg historyUnreadBarBorder historyUnreadBarFg
historyVideoMessageProgressFg
imageBg
importantTooltipBg importantTooltipFg
inputBorderFg
introBg introCoverBottomBg introCoverIconsFg introCoverTopBg introDescriptionFg
introTitleFg
lightButtonBg lightButtonBgOver lightButtonBgRipple lightButtonFg
lightButtonFgOver
mainMenuBg mainMenuCloudBg mainMenuCloudFg mainMenuCoverBg
mediaInFg mediaInFgSelected mediaOutFg mediaOutFgSelected mediaPlayerActiveFg
mediaPlayerBg mediaPlayerDisabledFg mediaPlayerInactiveFg
mediaviewBg mediaviewCaptionBg mediaviewCaptionFg mediaviewControlBg
mediaviewControlFg mediaviewFileBg mediaviewFileBlueCornerFg mediaviewFileExtFg
mediaviewFileGreenCornerFg mediaviewFileNameFg mediaviewFileRedCornerFg
mediaviewFileSizeFg mediaviewFileYellowCornerFg mediaviewMenuBg
mediaviewMenuBgOver mediaviewMenuBgRipple mediaviewMenuFg mediaviewPipControlsFg
mediaviewPipControlsFgOver mediaviewPipPlaybackActive mediaviewPlaybackActive
mediaviewPlaybackActiveOver mediaviewPlaybackIconFg mediaviewPlaybackIconFgOver
mediaviewPlaybackIconRipple mediaviewPlaybackInactiveOver
mediaviewPlaybackProgressFg mediaviewSaveMsgBg mediaviewSaveMsgFg
mediaviewTextLinkFg mediaviewTransparentBg mediaviewTransparentFg
mediaviewVideoBg
membersAboutLimitFg
menuBg menuBgOver menuBgRipple menuIconFg menuIconFgOver menuSeparatorFg
menuSubmenuArrowFg
msgBotKbIconFg msgBotKbRippleBg
msgDateImgBg msgDateImgBgOver msgDateImgBgSelected msgDateImgFg
msgFile1Bg msgFile1BgDark msgFile1BgOver msgFile1BgSelected
msgFile2Bg msgFile2BgDark msgFile2BgOver msgFile2BgSelected
msgFile3Bg msgFile3BgDark msgFile3BgOver msgFile3BgSelected
msgFile4Bg msgFile4BgDark msgFile4BgOver msgFile4BgSelected
msgFileInBg msgFileInBgOver msgFileInBgSelected
msgFileOutBg msgFileOutBgSelected
msgFileThumbLinkInFg msgFileThumbLinkInFgSelected msgFileThumbLinkOutFg
msgFileThumbLinkOutFgSelected
msgInBg msgInBgSelected msgInDateFg msgInDateFgSelected msgInMonoFg
msgInMonoFgSelected msgInServiceFg msgInServiceFgSelected msgInShadow
msgInShadowSelected
msgOutBg msgOutBgSelected msgOutDateFg msgOutDateFgSelected msgOutMonoFg
msgOutMonoFgSelected msgOutServiceFg msgOutServiceFgSelected msgOutShadow
msgOutShadowSelected
msgServiceBg msgServiceBgSelected msgServiceFg
msgWaveformInActive msgWaveformInActiveSelected msgWaveformInInactiveSelected
msgWaveformOutActive msgWaveformOutActiveSelected
notificationBg notificationSampleCloseFg notificationSampleNameFg
notificationSampleTextFg notificationSampleUserpicFg notificationsBoxMonitorFg
notificationsBoxScreenBg
outdatedBg outdatedFg outdateSoonBg
overviewCheckBg overviewCheckBgActive overviewCheckBorder overviewCheckFgActive
paymentsTipActive
photoCropFadeBg photoCropPointFg photoEditorItemBaseHandleFg
placeholderFg placeholderFgActive
premiumButtonBg2 premiumButtonFg premiumIconBg2
profileAdminStartFg profileStatusFgOver profileVerifiedCheckBg
profileVerifiedCheckFg
radialBg radialFg
rankAdminFg rankOwnerFg rankUserFg
scrollBarBg scrollBarBgOver scrollBg scrollBgOver
searchedBarBg searchedBarFg searchedTextCurrentMatchBg
searchedTextCurrentMatchFg searchedTextMatchBg searchedTextMatchFg
secretChatFg
settingsIconBg2 settingsIconFg
shadowFg
sideBarBadgeBg sideBarBadgeBgActive sideBarBadgeBgMutedActive sideBarBadgeFg
sideBarBg sideBarBgActive sideBarBgRipple sideBarIconFg sideBarIconFgActive
sideBarTextFg sideBarTextFgActive
slideFadeOutBg slideFadeOutShadowFg
sliderBgActive
smallCloseIconFg smallCloseIconFgOver
songCoverOverlayFg
statisticsChartActive
stickerPanDeleteBg stickerPanDeleteFg
stickerPreviewBg
titleBg titleBgActive titleButtonBg titleButtonBgActive titleButtonBgActiveOver
titleButtonBgOver titleButtonCloseBg titleButtonCloseBgActive
titleButtonCloseBgActiveOver titleButtonCloseBgOver titleButtonCloseFg
titleButtonCloseFgActive titleButtonCloseFgActiveOver titleButtonCloseFgOver
titleButtonFg titleButtonFgActive titleButtonFgActiveOver titleButtonFgOver
titleFg titleFgActive titleShadow
toastBg toastFg
tooltipBg tooltipBorderFg tooltipFg
topBarBg
trayCounterBg trayCounterFg
videoPlayIconBg videoPlayIconFg
walletBalanceFg walletSubBalanceFg walletTitleBg walletTitleBgActive
walletTitleButtonBg walletTitleButtonBgActive walletTitleButtonBgActiveOver
walletTitleButtonBgOver walletTitleButtonCloseBg walletTitleButtonCloseBgOver
walletTitleButtonCloseFg walletTitleButtonCloseFgOver walletTitleButtonFg
walletTitleButtonFgActive walletTitleButtonFgActiveOver walletTitleButtonFgOver
walletTopBg walletTopIconFg walletTopIconRipple walletTopLabelFg
windowActiveTextFg windowBg windowBgActive windowBgOver windowBgRipple
windowBoldFg windowBoldFgOver windowFg windowFgActive windowFgOver windowShadowFg
windowSubTextFg windowSubTextFgOver
youtubePlayIconBg youtubePlayIconFg
activeLineFgError botKbColor boxTextFgError boxTextFgGood callAnswerBgOuter
callBarBgMuted callBgButton callBgOpaque contactsStatusFgOnline creditsBg1
creditsBg3 creditsStroke currencyDisplay dialogsTextFgService
dialogsUnreadBgMuted emojiPanCategories groupCallForceMuted1
groupCallForceMuted2 groupCallForceMuted3 groupCallForceMutedBar1
groupCallForceMutedBar2 groupCallForceMutedBar3 groupCallLive1 groupCallLive2
groupCallMemberActiveStatus groupCallMemberInactiveStatus groupCallMuted1
groupCallMuted2 historyComposeAreaFgService historyIconFgInverted
imageBgTransparent importantTooltipFgLink introCoverPlaneInner
introCoverPlaneOuter introCoverPlaneTop introCoverPlaneTrace
mediaviewPipPlaybackInactive mediaviewPlaybackInactive menuFgDisabled
msgBotKbOverBgAdd msgImgReplyBarColor msgInReplyBarColor msgInReplyBarSelColor
msgOutReplyBarColor msgOutReplyBarSelColor msgSelectOverlay msgStickerOverlay
msgWaveformInInactive msgWaveformOutInactive overviewPhotoSelectOverlay
premiumButtonBg1 premiumButtonBg3 premiumIconBg1 premiumIconBg3 radialGradient
settingsIconBg1 settingsIconBg3 settingsIconBg4 settingsIconBg5 settingsIconBg6
settingsIconBg8 settingsIconBgArchive sideBarBadgeBgMuted sliderBgInactive
statisticsChartInactive statisticsChartLineBlue statisticsChartLineCyan
statisticsChartLineGolden statisticsChartLineGreen statisticsChartLineIndigo
statisticsChartLineLightblue statisticsChartLineLightgreen
statisticsChartLineOrange statisticsChartLinePurple statisticsChartLineRed
stickerPanPremium1 stickerPanPremium2 trayCounterBgMacInvert trayCounterBgMute
trayCounterFgMacInvert walletDisabledLook walletTravelLayer
windowShadowFgFallback
""".split()

# mix(a, b, t) в правилах Telegram: t=0 — a, t=1 — b (тот же blend()).
MIX_RE = re.compile(r"^mix\(\s*([^,]+?)\s*,\s*([^,]+?)\s*,\s*([0-9]*\.?[0-9]+)\s*\)$")

# Производные цвета: прозрачность и кромка. Имена начинаются с theme_,
# чтобы не пересекаться с палитрой libadwaita из [gtk4.named].
DERIVED_COLORS = [
    ("theme_window_bg", "rgba(bg, alpha.window)"),
    ("theme_chrome_bg", "rgba(surface, alpha.chrome)"),
    ("theme_sidebar_bg", "rgba(sidebar, alpha.sidebar)"),
    ("theme_card_bg", "rgba(card, alpha.card)"),
    ("theme_menu_bg", "rgba(popover, alpha.menu)"),
    ("theme_rim", "rgba(rim.color, rim.alpha)"),
]

# Ключи kitty, которые теперь живут в theme.conf.
KITTY_COLOR_KEYS = {
    "background", "foreground", "selection_background", "selection_foreground",
    "cursor", "cursor_text_color", "url_color", "background_opacity",
    "active_tab_background", "active_tab_foreground",
    "inactive_tab_background", "inactive_tab_foreground", "tab_bar_background",
} | {"color%d" % i for i in range(16)}

# Порядок QPalette::ColorRole в Qt 5.15 (и Qt 6): 22 роли.
QT_ROLE_ORDER = [
    "Window", "Background", "WindowText", "Foreground",
    "Base", "AlternateBase", "ToolTipBase", "ToolTipText",
    "Text", "PlaceholderText", "Button", "ButtonText",
    "BrightText", "Link", "LinkVisited", "Highlight",
    "HighlightedText", "Light", "Midlight", "Dark", "Mid", "Shadow",
]


def load_tokens():
    with open(TOKENS_PATH, "rb") as fh:
        return tomllib.load(fh)


def flatten(tokens):
    flat = dict(tokens["base"])
    for key, value in tokens["ansi"].items():
        flat["ansi.%s" % key] = value
    return {k: v.lower() for k, v in flat.items()}


def fmt_alpha(value):
    """0.95 -> '0.95', 0.5 -> '0.5', 1.0 -> '1'."""
    text = ("%.3f" % float(value)).rstrip("0").rstrip(".")
    return text or "0"


def fmt_number(value):
    """100 -> '100', 100.0 -> '100'."""
    return ("%g" % float(value))


class Theme:
    def __init__(self, tokens):
        self.tokens = tokens
        self.flat = flatten(tokens)
        self.legacy = {k.lower(): v.lower() for k, v in tokens["gtk"]["legacy"].items()}

    def alpha(self, value):
        """Прозрачность: число, имя из [alpha] или rim.alpha / alpha.window."""
        value = str(value).strip()
        try:
            return float(value)
        except ValueError:
            pass
        if "." in value:
            ns, key = value.split(".", 1)
            table = self.tokens.get(ns)
            if not isinstance(table, dict) or key not in table:
                raise KeyError("неизвестная прозрачность: %s" % value)
            return float(table[key])
        if value in self.tokens.get("alpha", {}):
            return float(self.tokens["alpha"][value])
        raise KeyError("неизвестная прозрачность: %s" % value)

    @staticmethod
    def rgba(color, alpha):
        """#hex + alpha -> '#hex' (при 1.0) или 'rgba(r, g, b, a)'."""
        if not color.startswith("#") or len(color) != 7:
            raise KeyError("rgba(): первый аргумент должен быть цветом, дано %s" % color)
        r, g, b = (int(color[i:i + 2], 16) for i in (1, 3, 5))
        if alpha >= 1.0:
            return "#%02x%02x%02x" % (r, g, b)
        return "rgba(%d, %d, %d, %s)" % (r, g, b, fmt_alpha(alpha))

    def call(self, fn, args):
        """rgba(token, alpha) и rgba(r, g, b, a) — только эти вызовы."""
        args = [a.strip() for a in args.split(",")]
        if fn not in ("rgba", "rgb"):
            raise KeyError("генератор не умеет %s()" % fn)
        if len(args) == 2:
            return self.rgba(self.resolve(args[0]), self.alpha(args[1]))
        if len(args) == 4:
            rgb = "#%02x%02x%02x" % tuple(
                max(0, min(255, int(round(float(a))))) for a in args[:3]
            )
            return self.rgba(rgb, self.alpha(args[3]))
        raise KeyError("rgba(): нужно 2 или 4 аргумента, дано %d" % len(args))

    def resolve(self, value):
        """Имя токена, #hex или вызов rgba(...) -> готовое значение CSS."""
        value = str(value).strip()
        if HEX6_RE.match(value):
            return value.lower()
        call = CALL_RE.match(value)
        if call:
            return self.call(call.group(1).lower(), call.group(2))
        if value in self.flat:
            return self.flat[value]
        if "." in value:
            ns, key = value.split(".", 1)
            table = self.tokens.get(ns)
            if isinstance(table, dict) and key in table:
                return self.resolve(str(table[key]))
        raise KeyError("неизвестный токен: %s" % value)

    def hex6(self, value):
        return self.resolve(value).lstrip("#").lower()

    # ── генераторы содержимого ───────────────────────────────────────
    def kitty_theme(self):
        out = [
            "# Сгенерировано x11-tools/theme/gen.py из theme/tokens.toml.",
            "# Правки здесь будут перезаписаны; меняйте токены.",
            "",
        ]
        for key in ("background", "foreground", "selection_background",
                    "selection_foreground", "cursor", "cursor_text_color",
                    "url_color"):
            out.append("%-22s %s" % (key, self.resolve(self.tokens["kitty"][key])))
        out.append("")
        for i in range(16):
            out.append("%-7s %s" % ("color%d" % i, self.flat["ansi.%d" % i]))
        out.append("")
        out.append("%-22s %s" % ("background_opacity", fmt_alpha(self.alpha("terminal"))))
        out.append("")
        for key in ("active_tab_background", "active_tab_foreground",
                    "inactive_tab_background", "inactive_tab_foreground",
                    "tab_bar_background"):
            out.append("%-22s %s" % (key, self.resolve(self.tokens["kitty"][key])))
        return "\n".join(out) + "\n"

    def kitty_conf(self, text):
        lines = text.splitlines(keepends=True)
        has_include = any(line.strip() == "include theme.conf" for line in lines)
        kept = []
        for line in lines:
            stripped = line.strip()
            if not stripped or stripped.startswith("#"):
                kept.append(line)
                continue
            key = stripped.split()[0]
            if key in KITTY_COLOR_KEYS:
                continue
            kept.append(line)
        if has_include:
            return "".join(kept)
        head = [
            "# Цвета (background, color0..15, вкладки) — в theme.conf:\n",
            "# генерируется theme/gen.py из theme/tokens.toml.\n",
            "include theme.conf\n",
            "\n",
        ]
        return "".join(head + kept)

    def gtk4_css(self, text):
        named = {k: self.resolve(v) for k, v in self.tokens["gtk4"]["named"].items()}

        def sub(m):
            name = m.group(2)
            if name in named:
                return "%s%s%s%s%s" % (m.group(1), name, m.group(3), named[name], m.group(5))
            return m.group(0)

        text = DEFINE_RE.sub(sub, text)
        text = self.recolor(text)[0]
        return self.apply_region(text)

    # ── генерируемый блок в gtk.css ──────────────────────────────────
    def motion_rules(self):
        """Переходы из [motion]: длительности и изинг — в токенах."""
        motion = self.tokens.get("motion", {})
        if not motion.get("enabled", True):
            return [
                "/* [motion].enabled = false — переходы выключены */",
                "*, *:hover, *:active { transition: none; }",
            ]
        fast = "%sms" % fmt_number(motion["fast_ms"])
        base = "%sms" % fmt_number(motion["base_ms"])
        slow = "%sms" % fmt_number(motion["slow_ms"])
        ease = motion.get("ease", "ease-out")

        def tr(*props):
            return ", ".join("%s %s %s" % (p, dur, ease) for p, dur in props)

        return [
            "/* ── 4. Анимации переходов: только `transition`, без `all` ─────",
            "   Список свойств явный: `all` в GTK анимирует margin/padding и",
            "   гонит пересчёт раскладки каждый кадр. Выделение строк файлов",
            "   не анимируется — Ctrl+A на 5 000 файлов дал бы 5 000 переходов. */",
            "",
            "/* 4.1. Сайдбар и список разделов окна настроек */",
            ".nautilus-window placessidebar .navigation-sidebar > row,",
            ".nautilus-window .settings-list > row {",
            "  transition: %s;" % tr(("background-color", base), ("color", base)),
            "}",
            "",
            "/* 4.2. Строки файлов: только наведение, выделение — мгновенно */",
            ".nautilus-window .nautilus-list-view columnview > listview > row,",
            ".nautilus-window .nautilus-network-view listview > row {",
            "  transition: %s;" % tr(("background-color", fast), ("color", fast)),
            "}",
            "",
            ".nautilus-window .nautilus-list-view columnview > listview > row:selected,",
            ".nautilus-window .nautilus-list-view columnview > listview > row:selected:hover,",
            ".nautilus-window .nautilus-network-view listview > row:selected {",
            "  transition: none;",
            "}",
            "",
            "/* 4.3. Сетка: ячейки — те же строки, но child */",
            ".nautilus-window .nautilus-grid-view gridview > child {",
            "  transition: %s;" % tr(("background-color", fast)),
            "}",
            "",
            "/* 4.4. Крошки пути и «⋯» меню пути */",
            ".nautilus-window #NautilusPathBar button,",
            ".nautilus-window #NautilusPathBar menubutton > button {",
            "  transition: %s;" % tr(("background-color", base), ("color", base)),
            "}",
            "",
            "/* 4.5. Кнопки шапки: история, поиск, режим, шестерёнка, окно */",
            ".nautilus-window windowhandle box.start > stack button,",
            ".nautilus-window windowhandle box.end .search-toggle,",
            ".nautilus-window windowhandle box.end .view-toggle,",
            ".nautilus-window windowhandle box.end > menubutton > button,",
            ".nautilus-window windowhandle box.end > button.settings-button,",
            ".nautilus-window windowhandle windowcontrols > button {",
            "  transition: %s;" % tr(
                ("background-color", base), ("color", base),
                ("border-color", base), ("box-shadow", slow),
            ),
            "}",
            "",
            "/* 4.6. Открытая пилюля поиска: рамка фокуса не щёлкает */",
            ".nautilus-window #NautilusQueryEditor,",
            ".nautilus-window entry:focus-within,",
            ".nautilus-window entry.search:focus-within {",
            "  transition: %s;" % tr(("border-color", slow), ("box-shadow", slow)),
            "}",
            "",
            "/* 4.7. Заголовки колонок и звезда «в избранное» */",
            ".nautilus-window .nautilus-list-view columnview > header button,",
            ".nautilus-window .nautilus-list-view button.star {",
            "  transition: %s;" % tr(("opacity", slow)),
            "}",
            "",
        ]

    def accent_assets_rules(self):
        """Ассеты Fluent, нарисованные синим PNG: гасим и красим токенами.

        У GtkScale с меткой (баланс в «Звуке») тема выбирает свой ассет
        правилом `scale.horizontal.marks-before:not(.marks-after) slider`,
        поэтому варианты с метками есть у каждого состояния.
        """
        assets = self.tokens.get("gtk4", {}).get("assets", {})

        def pick(name, default):
            return self.resolve(assets.get(name, default))

        accent = pick("slider", "accent")
        hover = pick("slider_hover", "accent_hover")
        active = pick("slider_active", "accent_pressed")
        disabled = pick("slider_disabled", "border_strong")
        line = pick("selected_line", "accent")
        focus = pick("focus", "accent")

        sliders = [
            "scale > trough > slider",
            "scale.marks-before > trough > slider",
            "scale.marks-after > trough > slider",
            "scale.horizontal.marks-before:not(.marks-after) > trough > slider",
            "scale.horizontal.marks-after:not(.marks-before) > trough > slider",
            "scale.vertical.marks-before:not(.marks-after) > trough > slider",
            "scale.vertical.marks-after:not(.marks-before) > trough > slider",
        ]

        def rule(selectors, body):
            return ([",\n".join(selectors) + " {"]
                    + ["  %s;" % decl for decl in body] + ["}"])

        out = rule(sliders, [
            "background-image: none",
            "background-color: %s" % accent,
            "box-shadow: 0 0 0 1px rgba(0, 0, 0, 0.35), 0 2px 4px rgba(0, 0, 0, 0.2)",
        ])
        out.append("")
        out += rule([s + ":hover" for s in sliders], [
            "background-image: none",
            "background-color: %s" % hover,
        ])
        out.append("")
        out += rule([s + ":active" for s in sliders], [
            "background-image: none",
            "background-color: %s" % active,
        ])
        out.append("")
        out += rule([s + ":disabled" for s in sliders], [
            "background-image: none",
            "background-color: %s" % disabled,
        ])
        out += [
            "",
            "/* линия выбора в сайдбаре (Fluent: синий selected-line.png) */",
            ".navigation-sidebar > row:selected,",
            "placessidebar .navigation-sidebar > row:selected {",
            "  background-image: image(%s);" % line,
            "}",
            "",
            "/* рамка фокуса поля ввода (Fluent: синий entry-focus-dark.png) */",
            "entry:focus-within,",
            "spinbutton:focus-within {",
            "  border-image-source: none;",
            "  box-shadow: inset 0 0 0 2px %s;" % focus,
            "}",
        ]
        return out

    def theme_region(self):
        """Блок @theme:begin … @theme:end: прозрачность, кромка, переходы."""
        rim = self.tokens.get("rim", {})
        width = rim.get("width", "1px")
        out = [
            REGION_BEGIN + " ──────────────────────────────────────────────",
            "   Сгенерировано theme/gen.py из theme/tokens.toml — секции [alpha],",
            "   [rim], [motion]. Правки внутри блока перезаписываются: меняйте",
            "   токены и делайте `make theme`. Бэкапы — ~/.cache/x11-theme-backups/.",
            "   ──────────────────────────────────────────────────────────────── */",
            "",
            "/* производные цвета: прозрачность поверхностей и контурный свет */",
        ]
        for name, expr in DERIVED_COLORS:
            out.append("@define-color %s %s;" % (name, self.resolve(expr)))
        out += [
            "",
            "/* libadwaita 1.7 читает --accent-*, а не @define-color: переменные",
            "   привязаны к @accent_bg_color при разборе его таблицы (раньше",
            "   нашего gtk.css). Переопределяем сами свойства — страховка для",
            "   виджетов, которые берут цвет через var(). */",
            ":root {",
            "  --accent-bg-color: %s !important;" % self.resolve("accent"),
            "  --accent-fg-color: %s !important;" % self.resolve("accent_fg"),
            "  --accent-color: %s !important;" % self.resolve("accent"),
            "}",
        ]
        out += [
            "",
            "/* ── стекло: фон окна из [alpha].window ───────────────────────────",
            "   1.0 — плотный фон, как раньше. Меньше — окно полупрозрачное:",
            "   под ним нужен blur (Blur my Shell → Applications), иначе видны",
            "   обои и чужие окна, и текст теряет контраст. Ниже 0.85 не опускать.",
            "   Списки файлов и поля ввода остаются плотными (см. 2.6). */",
            ".nautilus-window,",
            ".nautilus-window.background {",
            "  background-color: @theme_window_bg;",
            "}",
            "",
            "/* ── пустая папка: у AdwStatusPage класс `.view`, и Fluent красит",
            "   его в #191919. На непустой папке список прозрачный (2.6 в",
            "   ручном слое gtk.css), а заглушка «Папка пуста» рисовала серую",
            "   плашку вместо фона окна. Узел statuspage есть только у неё,",
            "   поэтому гасим фон точечно — фон окна и blur под ним видны. */",
            ".nautilus-window statuspage {",
            "  background-color: transparent;",
            "  background-image: none;",
            "}",
            "",
            "/* ── контурный свет: 1px-кромка цветом [rim].color ───────────────── */",
            "/* селектор не короче темы (fluent-dark.css: popover.background >",
            "   contents с фоном #2d2d2d): иначе правило темы перебьёт наше. */",
            "popover > contents,",
            "popover.background > contents {",
            "  background-color: @theme_menu_bg;",
            "  border: %s solid @theme_rim;" % width,
            "}",
            "",
            "/* ── сайдбар libadwaita: цвет из [base].sidebar ────────────────────",
            "   Fluent красит .sidebar-pane литералом #212121 (в backdrop —",
            "   #101010), а libadwaita читает --sidebar-bg-color, привязанный",
            "   к его @sidebar_bg_color при разборе темы. Перекрываем классом:",
            "   у Nautilus своё правило с большей специфичностью (прозрачная",
            "   карточка), его это не задевает. */",
            ".sidebar-pane,",
            ".sidebar-pane:backdrop {",
            "  background-color: @theme_sidebar_bg;",
            "}",
            "",
            "/* ── акцентные ассеты Fluent ───────────────────────────────────────",
            "   Ползунок шкалы, линия выбора в сайдбаре и рамка фокуса поля —",
            "   PNG в стоковом синем (#3281ea / #1a73e8), @define-color их не",
            "   берёт. У шкалы с меткой (баланс в «Звуке») тема выбирает",
            "   отдельный ассет более точным селектором, поэтому у каждого",
            "   состояния перечислены и варианты с метками. Цвета — [gtk4.assets]. */",
            "",
        ]
        out += self.accent_assets_rules()
        out += [""]
        out += self.motion_rules()
        out.append(REGION_END)
        return "\n".join(out) + "\n"

    def apply_region(self, text):
        """Заменить содержимое между маркерами @theme:begin / @theme:end."""
        start = text.find(REGION_BEGIN)
        end = text.find(REGION_END, start) if start >= 0 else -1
        if start < 0 or end < 0:
            raise SystemExit(
                "gtk.css: нет маркеров @theme:begin / @theme:end.\n"
                "Вставьте их после блока @define-color и повторите запуск."
            )
        end += len(REGION_END)
        if text[end:end + 1] == "\n":
            end += 1
        return text[:start] + self.theme_region() + text[end:]

    def shell_region(self):
        """Блок в shell-теме: поповеры и плотность QS из токенов.

        Тема Shell не генерируется целиком — это чужой файл. Блок стоит в
        конце и перекрывает значения темы (одна специфичность, позже = сильнее).
        """
        m = self.tokens.get("metrics", {})
        qs_radius = m.get("qs_radius", "20px")
        qs_padding = m.get("qs_padding", "12px")
        qs_spacing = m.get("qs_spacing", "12px")
        toggle_radius = m.get("qs_toggle_radius", "20px")
        toggle_width = m.get("qs_toggle_width", "224px")
        toggle_height = m.get("qs_toggle_height", "74px")
        icon_size = m.get("qs_icon_size", "18px")
        icon_pad = m.get("qs_icon_pad", "11px")
        slider_height = m.get("qs_slider_height", "8px")
        handle_radius = m.get("qs_handle_radius", "8px")
        slider_pill = m.get("qs_slider_pill_height", "52px")
        slider_icon_size = m.get("qs_slider_icon_size", "18px")
        slider_icon_pad = m.get("qs_slider_icon_pad", "9px")

        popup = self.resolve("rgba(popover, alpha.shell_menu)")
        rim = self.resolve("rgba(rim.color, rim.alpha)")
        accent = self.resolve("accent")
        accent_fg = self.resolve("accent_fg")
        tile = self.resolve("rgba(white, alpha.qs_tile)")
        tile_hover = self.resolve("rgba(white, alpha.qs_tile_hover)")
        icon_bg = self.resolve("rgba(white, alpha.qs_icon)")
        icon_bg_active = self.resolve("rgba(white, alpha.qs_icon_active)")
        active = self.resolve("rgba(accent, alpha.qs_active)")
        active_hover = self.resolve("rgba(accent_hover, alpha.qs_active)")
        subtitle = self.resolve("rgba(text, 0.65)")
        subtitle_active = self.resolve("rgba(accent_fg, 0.75)")
        focus = self.resolve("rgba(accent, 0.55)")
        separator = self.resolve("rgba(accent_fg, 0.30)")
        white = self.resolve("white")

        return "\n".join([
            SHELL_BEGIN + " ──────────────────────────────────────────────",
            "   Сгенерировано theme/gen.py из theme/tokens.toml — секции [alpha],",
            "   [rim], [metrics]. Блок стоит в конце файла и перекрывает тему:",
            "   меняйте токены и делайте `make theme`, здесь не править.",
            "   ──────────────────────────────────────────────────────────────── */",
            "",
            "/* поповеры: фон из [alpha].menu, кромка из [rim] */",
            ".popup-menu-content {",
            "\tbackground: %s;" % popup,
            "\tborder: 1px solid %s;" % rim,
            "}",
            "",
            "/* меню быстрых настроек: плотность из [metrics] */",
            ".quick-settings {",
            "\tpadding: %s !important;" % qs_padding,
            "\tborder-radius: %s !important;" % qs_radius,
            "}",
            "",
            ".quick-settings-grid {",
            "\tspacing-rows: %s;" % qs_spacing,
            "\tspacing-columns: %s;" % qs_spacing,
            "}",
            "",
            "/* плитки: выключенная — белое стекло, включённая — янтарь [alpha].qs_* */",
            ".quick-toggle {",
            "\tmin-width: %s;" % toggle_width,
            "\tmax-width: %s;" % toggle_width,
            "\tmin-height: %s;" % toggle_height,
            "\tborder-radius: %s;" % toggle_radius,
            "\tbackground-color: %s;" % tile,
            "}",
            "",
            ".quick-toggle:hover {",
            "\tbackground-color: %s;" % tile_hover,
            "}",
            "",
            "/* сплит-кнопка занимает ровно одну ячейку сетки, а не «плитка + стрелка» */",
            ".quick-toggle-has-menu,",
            ".quick-menu-toggle {",
            "\tmin-width: %s;" % toggle_width,
            "\tmax-width: %s;" % toggle_width,
            "\tmin-height: %s;" % toggle_height,
            "}",
            "",
            "/* внутренняя плитка сплита не диктует ширину: делит её со стрелкой */",
            ".quick-toggle-has-menu .quick-toggle,",
            ".quick-menu-toggle .quick-toggle {",
            "\tmin-width: 0;",
            "\tmax-width: none;",
            "}",
            "",
            "/* значок в белом кружке, как в Control Center */",
            ".quick-toggle .quick-toggle-icon {",
            "\ticon-size: %s;" % icon_size,
            "\tpadding: %s;" % icon_pad,
            "\tborder-radius: 999px;",
            "\tbackground-color: %s;" % icon_bg,
            "}",
            "",
            ".quick-toggle:checked .quick-toggle-icon {",
            "\tbackground-color: %s;" % icon_bg_active,
            "}",
            "",
            ".quick-toggle .quick-toggle-title {",
            "\tfont-size: 14px;",
            "\tfont-weight: 600;",
            "}",
            "",
            ".quick-toggle .quick-toggle-subtitle {",
            "\tfont-size: 0.82em;",
            "\tcolor: %s;" % subtitle,
            "}",
            "",
            ".quick-toggle:checked,",
            ".quick-menu-toggle .quick-toggle:checked,",
            ".quick-toggle-has-menu .quick-toggle:checked {",
            "\tcolor: %s;" % accent_fg,
            "\tbackground-color: %s;" % active,
            "\tborder-color: transparent;",
            "}",
            "",
            ".quick-toggle:checked:hover,",
            ".quick-menu-toggle .quick-toggle:checked:hover,",
            ".quick-toggle-has-menu .quick-toggle:checked:hover {",
            "\tcolor: %s;" % accent_fg,
            "\tbackground-color: %s;" % active_hover,
            "}",
            "",
            ".quick-toggle:checked .quick-toggle-subtitle {",
            "\tcolor: %s;" % subtitle_active,
            "}",
            "",
            "/* сплит-кнопка с меню: те же радиусы, что у плитки */",
            ".quick-menu-toggle .quick-toggle:ltr,",
            ".quick-toggle-has-menu .quick-toggle:ltr {",
            "\tborder-radius: %s 0 0 %s;" % (toggle_radius, toggle_radius),
            "}",
            "",
            ".quick-menu-toggle .quick-toggle:rtl,",
            ".quick-toggle-has-menu .quick-toggle:rtl {",
            "\tborder-radius: 0 %s %s 0;" % (toggle_radius, toggle_radius),
            "}",
            "",
            ".quick-toggle-has-menu .quick-toggle-menu-button {",
            "\tbackground-color: %s;" % tile,
            "\tcolor: inherit;",
            "}",
            "",
            ".quick-toggle-has-menu .quick-toggle-menu-button:ltr {",
            "\tborder-radius: 0 %s %s 0;" % (toggle_radius, toggle_radius),
            "}",
            "",
            ".quick-toggle-has-menu .quick-toggle-menu-button:rtl {",
            "\tborder-radius: %s 0 0 %s;" % (toggle_radius, toggle_radius),
            "}",
            "",
            ".quick-toggle-has-menu .quick-toggle-menu-button:hover {",
            "\tbackground-color: %s;" % tile_hover,
            "}",
            "",
            ".quick-toggle-has-menu .quick-toggle-menu-button:checked {",
            "\tcolor: %s;" % accent_fg,
            "\tbackground-color: %s;" % active,
            "}",
            "",
            ".quick-toggle-has-menu .quick-toggle-menu-button:checked:hover {",
            "\tbackground-color: %s;" % active_hover,
            "}",
            "",
            ".quick-toggle-has-menu:checked .quick-toggle-separator {",
            "\tbackground-color: %s;" % separator,
            "}",
            "",
            "/* системные кнопки (скриншот, настройки, блокировка, питание) */",
            ".quick-settings-system-item .icon-button {",
            "\tbackground-color: %s;" % tile,
            "}",
            "",
            ".quick-settings-system-item .icon-button:hover {",
            "\tbackground-color: %s;" % tile_hover,
            "}",
            "",
            "/* слайдеры громкости/яркости: пилюля 52 px, полоса 8 px, ручка 16 px,",
            "   круг значка 36 px — из [metrics].qs_slider_* (мокап qs-glass v3) */",
            ".quick-slider {",
            "\tmin-height: %s;" % slider_pill,
            "\tpadding: 0 %s;" % qs_padding,
            "\tborder-radius: %s;" % toggle_radius,
            "\tbackground-color: %s;" % tile,
            "}",
            "",
            ".quick-slider:hover {",
            "\tbackground-color: %s;" % tile_hover,
            "}",
            "",
            ".quick-slider .icon-button {",
            "\tpadding: %s;" % slider_icon_pad,
            "\tborder-radius: 999px;",
            "\tbackground-color: %s;" % icon_bg,
            "\tbox-shadow: none;",
            "}",
            "",
            ".quick-slider .icon-button:hover {",
            "\tbackground-color: %s;" % tile_hover,
            "}",
            "",
            ".quick-slider .icon-button StIcon {",
            "\ticon-size: %s;" % slider_icon_size,
            "}",
            "",
            ".quick-slider .slider-bin {",
            "\tpadding: 0;",
            "\tmargin: 0;",
            "\tbackground-color: transparent;",
            "\tborder-radius: 0;",
            "}",
            "",
            ".quick-slider .slider {",
            "\tcolor: %s;" % white,
            "\t-barlevel-height: %s;" % slider_height,
            "\t-barlevel-border-width: 0px;",
            "\t-barlevel-background-color: %s;" % tile_hover,
            "\t-barlevel-active-background-color: %s;" % accent,
            "\t-slider-handle-radius: %s;" % handle_radius,
            "}",
            "",
            "/* раскрытое меню плитки — та же кромка и стекло */",
            ".quick-toggle-menu {",
            "\tborder-radius: %s;" % qs_radius,
            "\tbackground-color: %s !important;" % popup,
            "\tbox-shadow: inset 0 0 0 1px %s;" % rim,
            "}",
            "",
            ".quick-toggle-menu .header .icon.active {",
            "\tbackground-color: %s;" % accent,
            "\tcolor: %s;" % accent_fg,
            "}",
            "",
            "/* фокус — янтарный, как в GTK-теме */",
            ".quick-toggle:focus,",
            ".slider-bin:focus,",
            ".icon-button:focus {",
            "\tbox-shadow: inset 0 0 0 2px %s !important;" % focus,
            "}",
            "",
            "/* стык сплит-плитки: кнопка-стрелка — часть плитки, а не соседняя пилюля.",
            "   В теме у неё border-left/right-width: 2px (прозрачный => зазор) и кромка",
            "   .icon-button (inset 0 0 0 1px) => двойной контур. Гасим, радиусы не меняем. */",
            ".quick-menu-toggle .quick-toggle-arrow:ltr,",
            ".quick-toggle-has-menu .quick-toggle-menu-button:ltr {",
            "\tborder-left-width: 0;",
            "\tbox-shadow: none;",
            "}",
            "",
            ".quick-menu-toggle .quick-toggle-arrow:rtl,",
            ".quick-toggle-has-menu .quick-toggle-menu-button:rtl {",
            "\tborder-right-width: 0;",
            "\tbox-shadow: none;",
            "}",
            SHELL_END,
        ]) + "\n"

    def apply_shell_region(self, text):
        """Заменить/дописать блок @theme:shell-* в shell-теме."""
        start = text.find(SHELL_BEGIN)
        if start < 0:
            if text and not text.endswith("\n"):
                text += "\n"
            return text + "\n" + self.shell_region()
        end = text.find(SHELL_END, start)
        if end < 0:
            raise SystemExit("shell-тема: есть %s без %s" % (SHELL_BEGIN, SHELL_END))
        end += len(SHELL_END)
        if text[end:end + 1] == "\n":
            end += 1
        return text[:start] + self.shell_region() + text[end:]

    def recolor(self, text):
        """Меняет старую сине-серую рампу на нейтральную. Возвращает (текст, замены)."""
        count = 0

        def sub(m):
            nonlocal count
            hexval = m.group(1).lower()
            if hexval in self.legacy:
                count += 1
                return "#" + self.legacy[hexval]
            return m.group(0)

        text = HEX_RE.sub(sub, text)

        for src, dst in self.legacy.items():
            r, g, b = (int(src[i:i + 2], 16) for i in (0, 2, 4))
            dr, dg, db = (int(dst[i:i + 2], 16) for i in (0, 2, 4))
            pattern = re.compile(
                r"(rgba?\(\s*)%d\s*,\s*%d\s*,\s*%d(?=\s*[,)])" % (r, g, b)
            )
            text, n = pattern.subn(r"\g<1>%d, %d, %d" % (dr, dg, db), text)
            count += n
        return text, count

    def qt_scheme(self):
        roles = self.tokens["qt"]["roles"]
        mix = float(self.tokens["qt"].get("disabled_mix", 0.55))
        bg = self.hex6("bg")

        active, disabled = [], []
        for role in QT_ROLE_ORDER:
            if role not in roles:
                raise KeyError("в [qt.roles] нет роли %s" % role)
            color = self.hex6(roles[role])
            active.append("#ff" + color)
            disabled.append("#ff" + blend(color, bg, mix))

        return (
            "[ColorScheme]\n"
            "active_colors=%s\n"
            "inactive_colors=%s\n"
            "disabled_colors=%s\n"
        ) % (", ".join(active), ", ".join(active), ", ".join(disabled))

    def firefox_css(self):
        lines = [
            "/* Сгенерировано x11-tools/theme/gen.py из theme/tokens.toml.",
            "   Не править: правьте токены и перезапускайте генератор. */",
            ":root {",
        ]
        for item in self.tokens["firefox"]["vars"]:
            raw = item["value"].strip()
            if raw.startswith("gradient:"):
                color = self.resolve(raw.split(":", 1)[1])
                value = "linear-gradient(%s, %s)" % (color, color)
            else:
                value = self.resolve(raw)
            lines.append("  %s: %s !important;" % (item["name"], value))
        lines.append("}")
        lines.append("")
        lines.append("/* пустой холст: about:blank без своего фона */")
        lines.append('@-moz-document url("about:blank") {')
        lines.append("  html, body {")
        lines.append("    background-color: %s !important;"
                     % self.resolve(self.tokens["firefox"]["canvas"]))
        lines.append("  }")
        lines.append("}")
        return "\n".join(lines) + "\n"

    def firefox_custom(self, text):
        if 'vesper-palette.css' in text:
            return text
        return '@import url("vesper-palette.css");\n' + text

    def firefox_content(self, text):
        """userContent.css: наш импорт последним в блоке @import.

        Контент — отдельный документ: переменные userChrome.css туда не
        попадают, поэтому палитру нужно подключать и здесь.
        """
        if "vesper-palette.css" in text:
            return text
        lines = text.splitlines(keepends=True)
        last_import = -1
        for i, line in enumerate(lines):
            stripped = line.strip()
            if stripped.startswith("@import"):
                last_import = i
            elif stripped and not stripped.startswith(("@namespace", "/*")):
                break
        import_line = '@import url("vesper-palette.css");\n'
        if last_import >= 0:
            lines.insert(last_import + 1, import_line)
            return "".join(lines)
        return import_line + text

    # ── Telegram Desktop ─────────────────────────────────────────────
    @staticmethod
    def telegram_rule(key, rules):
        """Правило [telegram.rules] для ключа: первое совпадение выигрывает."""
        for pattern, value in rules.items():
            if fnmatch.fnmatchcase(key, pattern):
                return str(value)
        raise SystemExit(
            "telegram: для ключа %s нет правила — допишите [telegram.rules]" % key
        )

    def telegram_color(self, value):
        """Токен, #hex или mix(a, b, t) -> #rrggbb.

        Клиент принимает и #rrggbbaa, но в Vesper прозрачных цветов нет:
        палитра Telegram — не стекло, alpha здесь только мешает.
        """
        value = value.strip()
        mixed = MIX_RE.match(value)
        if mixed:
            first = self.hex6(mixed.group(1))
            second = self.hex6(mixed.group(2))
            t = float(mixed.group(3))
            # Вне 0..1 blend() выдаст компоненты за границей байта и цвет
            # перестанет быть #rrggbb — клиент такую строку не разберёт.
            if not 0.0 <= t <= 1.0:
                raise SystemExit(
                    "telegram: %s — доля смеси t должна быть в 0..1, "
                    "иначе цвет выйдет за #rrggbb" % value
                )
            return "#" + blend(first, second, t)
        color = self.resolve(value)
        if not HEX6_RE.match(color):
            raise SystemExit(
                "telegram: %s — нужен #rrggbb, иначе клиент не поймёт" % value
            )
        return color.lower()

    def telegram_path(self):
        """Куда писать палитру: [telegram].file или имя из [telegram].name."""
        conf = self.tokens["telegram"]
        path = conf.get("file")
        if not path:
            path = ".cache/vesper-tdesktop-palette/%s.tdesktop-palette" % (
                conf.get("name", "Vesper"))
        return HOME / path

    def telegram_palette(self):
        """Содержимое .tdesktop-palette; None, если секции [telegram] нет.

        Формат — не JSON: клиент читает строки `ключ: #rrggbb;`
        (Window::Theme::ReadPaletteValues, window/themes/window_theme.cpp).
        Ключ без правила — ошибка: иначе в палитре молча появился бы
        дефолтный цвет и провал в интерфейсе искали бы глазами.
        """
        conf = self.tokens.get("telegram")
        if not conf:
            return None
        if len(TDESKTOP_KEYS) != 577 or len(set(TDESKTOP_KEYS)) != 577:
            raise SystemExit(
                "telegram: в TDESKTOP_KEYS %d ключей (%d уникальных), ждали 577"
                % (len(TDESKTOP_KEYS), len(set(TDESKTOP_KEYS)))
            )
        rules = conf.get("rules", {})
        # Шапки-комментария нет: файл — чистые пары `ключ: #rrggbb;`,
        # так его читает любая версия клиента. Что за файл и откуда он —
        # в theme/README.md и в пути кэша.
        lines = []
        for key in sorted(TDESKTOP_KEYS):
            lines.append("%s: %s;" % (key, self.telegram_color(
                self.telegram_rule(key, rules))))
        return "\n".join(lines) + "\n"


def blend(color, toward, t):
    """Смешать #hex с #hex: t=0 — color, t=1 — toward."""
    a = [int(color[i:i + 2], 16) for i in (0, 2, 4)]
    b = [int(toward[i:i + 2], 16) for i in (0, 2, 4)]
    out = [round(x * (1 - t) + y * t) for x, y in zip(a, b)]
    return "%02x%02x%02x" % tuple(out)


def set_ini(text, section, key, value):
    """Правит один ключ в INI-файле, остальные строки не трогает."""
    lines = text.splitlines()
    in_section = False
    section_seen = False
    key_done = False
    out = []
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            if in_section and not key_done:
                out.append("%s=%s" % (key, value))
                key_done = True
            in_section = stripped == "[%s]" % section
            if in_section:
                section_seen = True
            out.append(line)
            continue
        if in_section and "=" in stripped:
            name = stripped.split("=", 1)[0].strip()
            if name == key:
                out.append("%s=%s" % (key, value))
                key_done = True
                continue
        out.append(line)
    if in_section and not key_done:
        out.append("%s=%s" % (key, value))
        key_done = True
    if not section_seen:
        out.append("[%s]" % section)
        out.append("%s=%s" % (key, value))
    return "\n".join(out) + "\n"


def read(path):
    return path.read_text(encoding="utf-8")


def plan(theme):
    """Список (path, новое содержимое, описание)."""
    changes = []

    def add(path, content, desc):
        old = read(path) if path.exists() else None
        if old != content:
            changes.append((path, content, desc))

    add(KITTY_THEME, theme.kitty_theme(), "colors из токенов")
    add(KITTY_CONF, theme.kitty_conf(read(KITTY_CONF)), "include theme.conf, цвета убраны")

    gtk4 = theme.gtk4_css(read(GTK4_CSS))
    add(GTK4_CSS, gtk4, "именованные цвета + перекраска")

    theme_css, n = theme.recolor(read(GTK4_THEME))
    add(GTK4_THEME, theme_css, "перекраска рампы Fluent (%d)" % n)

    gtk3, n3 = theme.recolor(read(GTK3_CSS))
    add(GTK3_CSS, gtk3, "перекраска рампы (%d)" % n3)

    add(QT5_COLOR, theme.qt_scheme(), "схема Qt5")
    qt5 = set_ini(read(QT5_CONF), "Appearance", "color_scheme_path", str(QT5_COLOR))
    qt5 = set_ini(qt5, "Appearance", "custom_palette", "true")
    add(QT5_CONF, qt5, "color_scheme_path -> Vesper, custom_palette=true")

    add(QT6_COLOR, theme.qt_scheme(), "схема Qt6")
    if QT6_CONF.exists():
        qt6 = set_ini(read(QT6_CONF), "Appearance", "color_scheme_path", str(QT6_COLOR))
        qt6 = set_ini(qt6, "Appearance", "custom_palette", "true")
    else:
        qt6 = "[Appearance]\ncolor_scheme_path=%s\ncustom_palette=true\n" % QT6_COLOR
    add(QT6_CONF, qt6, "схема Qt6 (qt6ct не установлен — на будущее)")

    palette = theme.telegram_palette()
    if palette is not None:
        add(theme.telegram_path(), palette,
            "палитра Telegram (%d ключей)" % len(TDESKTOP_KEYS))

    chrome = HOME / ".mozilla" / "firefox" / theme.tokens["firefox"]["profile"] / "chrome"
    ff_css = chrome / "vesper-palette.css"
    ff_custom = chrome / "customChrome.css"
    if not chrome.is_dir():
        raise SystemExit("нет каталога профиля Firefox: %s" % chrome)
    add(ff_css, theme.firefox_css(), "переменные chrome")
    add(ff_custom, theme.firefox_custom(read(ff_custom)), "@import vesper-palette.css")

    profile = chrome.parent
    ff_content = chrome / "userContent.css"
    content_old = read(ff_content) if ff_content.exists() else ""
    add(ff_content, theme.firefox_content(content_old),
        "@import vesper-palette.css (new tab и about:*)")

    shell_path = HOME / theme.tokens["shell"]["theme_file"]
    if shell_path.exists():
        add(shell_path, theme.apply_shell_region(read(shell_path)),
            "поповеры и QS из [alpha], [rim], [metrics]")

    return changes


def check_shell(theme):
    path = HOME / theme.tokens["shell"]["theme_file"]
    if not path.exists():
        return ["shell: нет %s" % path]
    text = read(path)
    problems = []
    expected = [
        ("панель", theme.resolve("rgba(bg, alpha.panel)")),
        ("поповеры Shell", theme.resolve("rgba(popover, alpha.shell_menu)")),
        ("кромка поповеров", theme.resolve("rgba(rim.color, rim.alpha)")),
        ("активная плитка QS", theme.resolve("rgba(accent, alpha.qs_active)")),
    ]
    for label, value in expected:
        if value not in text:
            problems.append("shell: %s не %s" % (label, value))
    accent = theme.resolve("accent")
    accent_rgb = "%d, %d, %d" % tuple(int(accent[i:i + 2], 16) for i in (1, 3, 5))
    if accent_rgb not in text:
        problems.append("shell: нет янтарного акцента %s" % accent_rgb)
    return problems


def short_diff(old, new, limit=60):
    old_lines = old.splitlines(keepends=True)
    new_lines = new.splitlines(keepends=True)
    diff = list(difflib.unified_diff(old_lines, new_lines, "было", "стало", n=1))
    if len(diff) > limit:
        diff = diff[:limit] + ["… (дифф обрезан)\n"]
    return "".join(diff)


def backup(paths):
    # Микросекунды в имени и суффикс при совпадении: параллельные --apply
    # в одну секунду не затирают бэкапы друг друга.
    stamp = time.strftime("%Y%m%d-%H%M%S")
    micro = (time.time_ns() // 1000) % 1000000
    base = "%s-%06d" % (stamp, micro)
    BACKUP_ROOT.mkdir(parents=True, exist_ok=True)
    suffix = 0
    while True:
        name = base if suffix == 0 else "%s-%d" % (base, suffix)
        target = BACKUP_ROOT / name
        try:
            target.mkdir()
            break
        except FileExistsError:
            suffix += 1
    names = []
    for path in paths:
        flat = str(path).replace("/", "__")
        shutil.copy2(path, target / flat)
        names.append(target / flat)
    return target, names


def write_atomic(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp_name = tempfile.mkstemp(prefix=path.name + ".", suffix=".tmp",
                                    dir=str(path.parent))
    tmp = Path(tmp_name)
    try:
        os.close(fd)
        tmp.write_text(content, encoding="utf-8")
        if path.exists():
            shutil.copymode(path, tmp)
        os.replace(tmp, path)
    except BaseException:
        tmp.unlink(missing_ok=True)
        raise


def main():
    parser = argparse.ArgumentParser(description="Генератор темы Vesper")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--apply", action="store_true", help="записать изменения")
    group.add_argument("--check", action="store_true", help="код 1, если есть расхождения")
    group.add_argument("--dry", action="store_true",
                       help="сухой прогон (поведение по умолчанию)")
    args = parser.parse_args()

    theme = Theme(load_tokens())
    changes = plan(theme)
    problems = check_shell(theme)

    if args.check:
        for path, _, desc in changes:
            print("расходится: %s (%s)" % (path, desc))
        for problem in problems:
            print(problem)
        return 1 if changes or problems else 0

    if not changes:
        print("всё уже соответствует токенам: %s" % TOKENS_PATH)
    for path, content, desc in changes:
        old = read(path) if path.exists() else ""
        print("=" * 70)
        print("%s  [%s]" % (path, desc))
        if path.exists():
            print(short_diff(old, content))
        else:
            print(content if len(content) < 2000 else "(новый файл)")

    for problem in problems:
        print("! " + problem)

    if not args.apply:
        print("\nСухой прогон. Записать: python3 theme/gen.py --apply")
        return 0

    if changes:
        target, names = backup([p for p, _, _ in changes if p.exists()])
        for path, content, _ in changes:
            write_atomic(path, content)
        print("\nЗаписано файлов: %d. Бэкап: %s" % (len(changes), target))
        print("Перезапустить: nautilus -q; kitty; Firefox; Qt-приложения.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
