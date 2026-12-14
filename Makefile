CC      ?= gcc
CFLAGS  ?= -O2 -Wall -Wextra
VERSION ?= 0.1.0
CFLAGS  += -DVERSION='"$(VERSION)"'
BIN     := bin
PREFIX  ?= $(HOME)/.local
AUTOSTART := $(HOME)/.config/autostart
NAUTILUS_EXT := $(HOME)/.local/share/nautilus-python/extensions
NAUTILUS_SCRIPTS := $(HOME)/.local/share/nautilus/scripts
NAUTILUS_MO := /usr/share/locale/ru/LC_MESSAGES/nautilus.mo
TEMPLATES := $(HOME)/Templates
DIST    := dist

TOOLS := $(BIN)/midmove $(BIN)/headbat $(BIN)/nautilus-refresh $(BIN)/micmon \
         $(BIN)/evshot
TESTS := $(BIN)/midmove-test $(BIN)/drag-end-test $(BIN)/drag-stress \
         $(BIN)/headbat-protocol-test $(BIN)/nautilus-refresh-test

all: $(TOOLS)

$(BIN)/midmove: midmove/midmove.c
	@mkdir -p $(BIN)
	$(CC) $(CFLAGS) -o $@ $< -lX11 -ldl

# headbat: GTK/appindicator грузятся через dlopen, заголовки не нужны.
$(BIN)/headbat: headbat/headbat.c headbat/protocol.c headbat/headbat.h
	@mkdir -p $(BIN)
	$(CC) $(CFLAGS) -o $@ headbat/headbat.c headbat/protocol.c -ldl

$(BIN)/headbat-protocol-test: headbat/tests/protocol_test.c headbat/protocol.c headbat/headbat.h
	@mkdir -p $(BIN)
	$(CC) $(CFLAGS) -o $@ headbat/tests/protocol_test.c headbat/protocol.c

$(BIN)/midmove-test: midmove/tests/midmove_test.c
	@mkdir -p $(BIN)
	$(CC) $(CFLAGS) -o $@ $< -lX11 -ldl

$(BIN)/drag-end-test: midmove/tests/drag_end_test.c
	@mkdir -p $(BIN)
	$(CC) $(CFLAGS) -o $@ $< -lX11 -ldl

$(BIN)/drag-stress: midmove/tests/drag_stress.c
	@mkdir -p $(BIN)
	$(CC) $(CFLAGS) -o $@ $< -lX11 -ldl

# nautilus-refresh: Ctrl+R в окно Nautilus (XTest через dlopen, как в midmove).
$(BIN)/nautilus-refresh: nautilus-refresh/nautilus_refresh.c
	@mkdir -p $(BIN)
	$(CC) $(CFLAGS) -o $@ $< -lX11 -ldl

$(BIN)/nautilus-refresh-test: nautilus-refresh/tests/refresh_test.c
	@mkdir -p $(BIN)
	$(CC) $(CFLAGS) -o $@ $< -lX11

# micmon: loopback «микрофон → выход» (libpulse, заголовки — libpulse-dev).
$(BIN)/micmon: micmon/micmon.c
	@mkdir -p $(BIN)
	$(CC) $(CFLAGS) -o $@ $< -lpulse

# evshot: Print через evdev — срабатывает, даже когда открыто меню и хоткей
# X до обработчика не доходит (см. evshot/README.md). Зависимостей нет.
$(BIN)/evshot: evshot/evshot.c
	@mkdir -p $(BIN)
	$(CC) $(CFLAGS) -o $@ $<

tests: $(TESTS)

test: all $(TESTS)
	@echo "== запускаю midmove и автотесты =="
	@./$(BIN)/midmove & pid=$$!; sleep 1; \
	  if ./$(BIN)/midmove-test; then rc=0; else rc=1; fi; \
	  kill $$pid 2>/dev/null; \
	  ./$(BIN)/headbat-protocol-test || rc=1; \
	  ./$(BIN)/nautilus-refresh-test ./$(BIN)/nautilus-refresh || rc=1; \
	  exit $$rc

install: all install-templates install-scripts
	install -Dm755 $(BIN)/midmove $(PREFIX)/bin/midmove
	install -Dm755 $(BIN)/headbat $(PREFIX)/bin/headbat
	install -Dm755 $(BIN)/nautilus-refresh $(PREFIX)/bin/nautilus-refresh
	install -Dm755 $(BIN)/micmon $(PREFIX)/bin/micmon
	install -Dm755 $(BIN)/evshot $(PREFIX)/bin/evshot
	install -Dm755 theme/tset.py $(PREFIX)/bin/theme-tset
	install -Dm644 nautilus-refresh/nautilus_refresh.py $(NAUTILUS_EXT)/nautilus_refresh.py
	install -d $(AUTOSTART)
	sed 's|@EXEC@|$(PREFIX)/bin/midmove|' midmove/midmove.desktop.in > $(AUTOSTART)/midmove.desktop
	sed 's|@EXEC@|$(PREFIX)/bin/headbat|' headbat/headbat.desktop.in > $(AUTOSTART)/headbat.desktop
	sed 's|@EXEC@|$(PREFIX)/bin/evshot|' evshot/evshot.desktop.in > $(AUTOSTART)/evshot.desktop
	install -Dm644 headbat/icons/headbat.svg $(HOME)/.local/share/icons/hicolor/scalable/apps/headbat.svg
	@echo "установлено: $(PREFIX)/bin/{midmove,headbat,nautilus-refresh}, расширение Nautilus,"
	@echo "            автозапуск GNOME и иконка"
	@echo "пункт «Обновить» появится после перезапуска Nautilus: nautilus -q"
	@echo "для доступа к донглу G435 без root установите udev-rule (нужен sudo):"
	@echo "  sudo install -Dm644 headbat/70-headbat.rules /etc/udev/rules.d/70-headbat.rules"
	@echo "  sudo udevadm control --reload && sudo udevadm trigger"
	@echo "evshot (Print при открытом меню) требует udev-rule и снятия Print с GNOME:"
	@echo "  sudo install -Dm644 evshot/71-evshot.rules /etc/udev/rules.d/71-evshot.rules"
	@echo "  sudo udevadm control --reload && sudo udevadm trigger --subsystem-match=input"
	@echo "  подробности: evshot/README.md"

uninstall:
	rm -f $(PREFIX)/bin/midmove $(PREFIX)/bin/headbat $(PREFIX)/bin/nautilus-refresh
	rm -f $(PREFIX)/bin/micmon
	rm -f $(PREFIX)/bin/evshot
	rm -f $(AUTOSTART)/midmove.desktop $(AUTOSTART)/headbat.desktop
	rm -f $(AUTOSTART)/evshot.desktop
	rm -f $(NAUTILUS_EXT)/nautilus_refresh.py
	rm -f "$(NAUTILUS_SCRIPTS)/Копировать путь" "$(NAUTILUS_SCRIPTS)/Сделать исполняемым" \
	      "$(NAUTILUS_SCRIPTS)/Сжать в tar.gz" "$(NAUTILUS_SCRIPTS)/Открыть в редакторе"
	rm -f $(HOME)/.local/share/icons/hicolor/scalable/apps/headbat.svg
	@echo "удалено (udev-rule в /etc и шаблоны в $(TEMPLATES) удалите вручную, если ставили)"

# Шаблоны «Создать документ» для Nautilus: ~/Templates — его штатный источник.
# cp -n: существующие файлы пользователя не перезаписываются.
install-templates:
	install -d "$(TEMPLATES)"
	@set -e; for f in nautilus-templates/*; do \
	  b=$$(basename "$$f"); \
	  if [ "$$b" = "README.md" ]; then continue; fi; \
	  cp -n "$$f" "$(TEMPLATES)/$$b"; \
	done
	@echo "шаблоны «Создать документ»: $(TEMPLATES) → $$(ls '$(TEMPLATES)' | tr '\n' ' ')"

# Скрипты для меню Nautilus «Скрипты»: ~/.local/share/nautilus/scripts.
# Наши файлы перезаписываются (репозиторий — источник), чужие не трогаются.
install-scripts:
	install -d "$(NAUTILUS_SCRIPTS)"
	@set -e; for f in nautilus-scripts/*; do \
	  b=$$(basename "$$f"); \
	  if [ "$$b" = "README.md" ]; then continue; fi; \
	  install -m755 "$$f" "$(NAUTILUS_SCRIPTS)/$$b"; \
	done
	@echo "скрипты Nautilus: $(NAUTILUS_SCRIPTS) → $$(ls '$(NAUTILUS_SCRIPTS)' | tr '\n' ' ')"

# Объединённая сборка Nautilus: места в сайдбаре + иконки меню + перевод
# (см. nautilus-custom/README.md). Долго: ~5 минут и ~150 сборочных пакетов.
nautilus-custom:
	./nautilus-custom/rebuild.sh

install-nautilus-custom:
	./nautilus-custom/rebuild.sh install

# Проверка, что в системе стоит наша сборка (те же проверки, что в README).
check-nautilus:
	@./nautilus-custom/check.sh

# Зажать пакет: иначе первый apt upgrade вернёт стоковый Nautilus и снесёт
# все правки. Обновления безопасности после hold — ставить вручную,
# повторяя сборку на новой версии.
hold-nautilus:
	sudo apt-mark hold nautilus nautilus-data libnautilus-extension4
	@apt-mark showhold | grep -E '^(nautilus|libnautilus-extension4)' || true

unhold-nautilus:
	sudo apt-mark unhold nautilus nautilus-data libnautilus-extension4

# Локальная сборка mutter с правкой «голая средняя кнопка над kitty двигает
# окно» — это midmove для Wayland (см. mutter-custom/README.md). Долго:
# ~15 минут. Один раз нужен `sudo apt-get build-dep mutter`.
mutter-custom:
	./mutter-custom/rebuild.sh

install-mutter-custom:
	./mutter-custom/rebuild.sh install

check-mutter:
	@./mutter-custom/check.sh

hold-mutter:
	sudo apt-mark hold libmutter-16-0 mutter-common mutter-common-bin gir1.2-mutter-16
	@apt-mark showhold | grep -E '^(libmutter-16-0|mutter-common|gir1.2-mutter)' || true

unhold-mutter:
	sudo apt-mark unhold libmutter-16-0 mutter-common mutter-common-bin gir1.2-mutter-16

# Настройки GNOME с пунктом «Прослушивать микрофон» в панели «Звук»
# (см. gnome-control-center-custom/README.md). Логика loopback — micmon.
# Требует один раз: sudo apt-get build-dep gnome-control-center (~50 пакетов).
control-center:
	./gnome-control-center-custom/rebuild.sh

install-control-center:
	./gnome-control-center-custom/rebuild.sh install

check-control-center:
	@./gnome-control-center-custom/check.sh

hold-control-center:
	sudo apt-mark hold gnome-control-center gnome-control-center-data

unhold-control-center:
	sudo apt-mark unhold gnome-control-center gnome-control-center-data

# Иконочная тема для иконок меню: Fluent System Icons (MIT, Microsoft).
# См. nautilus-menu-icons/README.md → «Своя тема иконок».
ICONS_THEME := $(HOME)/.local/share/icons/Win11-Menus

install-icons-theme:
	@mkdir -p $(ICONS_THEME)
	cp -r nautilus-menu-icons/theme/. $(ICONS_THEME)/
	-gsettings set org.gnome.desktop.interface icon-theme 'Win11-Menus'
	@echo "иконки меню: $(ICONS_THEME) (тема Win11-Menus)"
	@echo "откат: gsettings set org.gnome.desktop.interface icon-theme FluentFolders && nautilus -q"

# Оформление окна настроек (патч nautilus-settings-window): дописываем
# правила в ~/.config/gtk-4.0/gtk.css между маркерами. Вшить их в
# приложение нельзя — пользовательский CSS имеет приоритет USER.
GTK_CSS := $(HOME)/.config/gtk-4.0/gtk.css

install-settings-css:
	@if grep -q '>>> nautilus-settings-window' $(GTK_CSS); then \
	    echo "правила окна настроек уже в $(GTK_CSS)"; \
	else \
	    { echo; echo "/* >>> nautilus-settings-window */"; \
	      cat nautilus-settings-window/settings.css; \
	      echo "/* <<< nautilus-settings-window */"; } >> $(GTK_CSS); \
	    echo "дописано в $(GTK_CSS)"; \
	fi
	-nautilus -q
	@echo "откат: удалить блок между >>> и <<< nautilus-settings-window"

# Расширение Shell: быстрые настройки в духе Control Center. Ставится в
# пользовательский каталог расширений, откат — gnome-extensions disable.
QS_EXT := $(HOME)/.local/share/gnome-shell/extensions/qs-control-center@hatebyfate

install-qs:
	@mkdir -p $(QS_EXT)
	cp qs-control-center/metadata.json qs-control-center/*.js \
	   qs-control-center/*.css $(QS_EXT)/
	-gnome-extensions enable qs-control-center@hatebyfate
	@echo "расширение: $(QS_EXT)"
	@echo "откат: gnome-extensions disable qs-control-center@hatebyfate"

uninstall-qs:
	-gnome-extensions disable qs-control-center@hatebyfate
	rm -rf $(QS_EXT)

check-qs:
	@./qs-control-center/check.sh

# Расширение Shell: своё размытие панели, поповеров, быстрых настроек и dash
# (см. vesper-blur/README.md). Blur my Shell остаётся только для окон приложений.
VESPER_BLUR_EXT := $(HOME)/.local/share/gnome-shell/extensions/vesper-blur@hatebyfate

# CSS у расширения пока нет — копируются только metadata.json и *.js.
# check.sh запускается через sh: git не всегда сохраняет бит исполнения.
install-vesper-blur:
	@mkdir -p $(VESPER_BLUR_EXT)
	cp vesper-blur/metadata.json vesper-blur/*.js $(VESPER_BLUR_EXT)/
	-gnome-extensions enable vesper-blur@hatebyfate
	@echo "расширение: $(VESPER_BLUR_EXT)"
	@echo "откат: gnome-extensions disable vesper-blur@hatebyfate"

uninstall-vesper-blur:
	-gnome-extensions disable vesper-blur@hatebyfate
	rm -rf $(VESPER_BLUR_EXT)

check-vesper-blur:
	@sh ./vesper-blur/check.sh

# midmove на Wayland: то же перетаскивание kitty средней кнопкой, но через
# расширение Shell (compositor), а не XTest. Ставится рядом с X11-бинарником,
# они не конфликтуют: на X11 расширение просто не загрузится.
MIDMOVE_EXT := $(HOME)/.local/share/gnome-shell/extensions/midmove@hatebyfate

install-midmove-wayland:
	@mkdir -p $(MIDMOVE_EXT)
	cp midmove/wayland/midmove@hatebyfate/metadata.json \
	   midmove/wayland/midmove@hatebyfate/*.js $(MIDMOVE_EXT)/
	-gnome-extensions enable midmove@hatebyfate
	@echo "расширение: $(MIDMOVE_EXT)"
	@echo "откат: gnome-extensions disable midmove@hatebyfate"

uninstall-midmove-wayland:
	-gnome-extensions disable midmove@hatebyfate
	rm -rf $(MIDMOVE_EXT)

# Тема Vesper: один источник цветов (theme/tokens.toml) -> kitty, GTK4/GTK3,
# Qt5/Qt6, Firefox, палитра Telegram Desktop. Shell-тему только проверяет.
# См. theme/README.md.
THEME := theme

theme:
	python3 $(THEME)/gen.py --apply
	python3 $(THEME)/settings.py --apply

theme-dry:
	python3 $(THEME)/gen.py --dry
	python3 $(THEME)/settings.py

theme-check:
	python3 $(THEME)/gen.py --check
	python3 $(THEME)/settings.py --check

# Старые имена целей ведут в объединённую сборку: отдельные сборки затирали
# друг друга (общий /usr/bin/nautilus и nautilus.mo).
menu-icons places-hide:
	./nautilus-custom/rebuild.sh

install-menu-icons install-places-hide:
	./nautilus-custom/rebuild.sh install

release: all
	rm -rf release
	install -d release/DEBIAN release/usr/bin release/usr/share/applications \
	           release/usr/share/icons/hicolor/scalable/apps \
	           release/usr/share/nautilus-python/extensions \
	           release/usr/lib/udev/rules.d release/etc/xdg/autostart
	install -s -Dm755 $(BIN)/midmove release/usr/bin/midmove
	install -s -Dm755 $(BIN)/headbat release/usr/bin/headbat
	install -s -Dm755 $(BIN)/nautilus-refresh release/usr/bin/nautilus-refresh
	install -s -Dm755 $(BIN)/micmon release/usr/bin/micmon
	install -s -Dm755 $(BIN)/evshot release/usr/bin/evshot
	install -Dm644 nautilus-refresh/nautilus_refresh.py \
	             release/usr/share/nautilus-python/extensions/nautilus_refresh.py
	install -Dm644 headbat/icons/headbat.svg release/usr/share/icons/hicolor/scalable/apps/headbat.svg
	install -Dm644 headbat/70-headbat.rules release/usr/lib/udev/rules.d/70-headbat.rules
	install -Dm644 evshot/71-evshot.rules release/usr/lib/udev/rules.d/71-evshot.rules
	install -Dm644 midmove/midmove.desktop.in release/usr/share/applications/midmove.desktop
	sed -i 's|@EXEC@|/usr/bin/midmove|' release/usr/share/applications/midmove.desktop
	install -Dm644 headbat/headbat.desktop.in release/usr/share/applications/headbat.desktop
	sed -i -e 's|@EXEC@|/usr/bin/headbat|' -e 's|^Icon=.*|Icon=headbat|' release/usr/share/applications/headbat.desktop
	install -Dm644 midmove/midmove.desktop.in release/etc/xdg/autostart/midmove.desktop
	sed -i 's|@EXEC@|/usr/bin/midmove|' release/etc/xdg/autostart/midmove.desktop
	install -Dm644 headbat/headbat.desktop.in release/etc/xdg/autostart/headbat.desktop
	sed -i -e 's|@EXEC@|/usr/bin/headbat|' -e 's|^Icon=.*|Icon=headbat|' release/etc/xdg/autostart/headbat.desktop
	install -Dm644 evshot/evshot.desktop.in release/etc/xdg/autostart/evshot.desktop
	sed -i 's|@EXEC@|/usr/bin/evshot|' release/etc/xdg/autostart/evshot.desktop
	cp packaging/x11-tools/DEBIAN/control release/DEBIAN/control
	sed -i "s/^Version:.*/Version: $(VERSION)/" release/DEBIAN/control
	cp packaging/x11-tools/DEBIAN/copyright release/DEBIAN/copyright
	mkdir -p $(DIST)
	dpkg-deb --build --root-owner-group release $(DIST)/x11-tools_$(VERSION)_amd64.deb

deb: release
	@echo "собрано: $(DIST)/x11-tools_$(VERSION)_amd64.deb"

clean:
	rm -rf $(BIN) release

.PHONY: all tests test install install-templates install-scripts uninstall clean release deb \
        menu-icons install-menu-icons \
        places-hide install-places-hide \
        nautilus-custom install-nautilus-custom check-nautilus \
        hold-nautilus unhold-nautilus \
        mutter-custom install-mutter-custom check-mutter \
        hold-mutter unhold-mutter \
        control-center install-control-center check-control-center \
        hold-control-center unhold-control-center \
        theme theme-dry theme-check \
        install-vesper-blur uninstall-vesper-blur check-vesper-blur
