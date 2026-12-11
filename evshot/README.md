# evshot

Скриншот по **Print** работает, даже когда открыто меню (контекстное меню
файла, панель быстрых настроек, меню приложения).

## Зачем

Хоткей в GNOME идёт через X: `gsd-media-keys` держит пассивный захват клавиши,
а любое открытое меню берёт клавиатуру в монопольный захват (active keyboard
grab). Пока меню открыто, нажатие до обработчика не доходит — ни `flameshot`,
ни родной скриншот GNOME не запускаются. Проверено на этой системе: при
открытом меню Nautilus Print не оставлял ни процесса, ни записи в журнале;
родной UI GNOME (`show-screenshot-ui`) при открытом меню тоже не открывался.

В Windows Print Screen читает драйверный хук — ниже приложений и меню.
`evshot` делает то же самое: читает клавиатуры через evdev (`/dev/input/event*`)
мимо X и сам запускает команду.

## Как работает

- Находит устройства, которые умеют `KEY_SYSRQ` (Print), раз в 5 с
  пересканирует `/dev/input` — подключённая позже клавиатура подхватится сама.
- На нажатие Print (не на автоповтор) запускает команду, по умолчанию
  `flameshot gui`.
- Не запускает второй снимок, если `flameshot gui` уже работает.
- Дребезг 400 мс: одно нажатие может прийти с двух устройств (клавиатура и её
  «System Control» интерфейс).
- Сама ничего не снимает: снимает `flameshot` (или что укажете).

Открытое меню при этом попадает в снимок: flameshot захватывает экран целиком,
меню закрывается уже после кадра.

## Wayland

На Wayland evshot **сам выходит** (пишет в журнал «сессия Wayland — хоткей
обрабатывает Shell»): там compositor получает клавиши раньше клиента, меню
хоткей не блокирует, и Print достаточно отдать родному скриншоту GNOME:

```sh
gsettings set org.gnome.shell.keybindings show-screenshot-ui "['Print']"
```

Двойного снимка при этом не будет: evshot в Wayland-сессии не работает.

**Проверено 2026-12-11:** на Wayland Print при **открытом меню** тоже работает —
открытые QS/контекстное меню хоткей не блокируют, UI снимка появляется. То есть
обходной путь evshot нужен только на X11; при возврате на X11
(`~/debian-assistant/scripts/gdm-session.sh x11`) он снова актуален, удалять его
из проекта не надо. Автозапуск на Wayland безвреден: процесс сразу выходит.

## Сборка и установка

```sh
make bin/evshot      # собрать
make install         # поставить в ~/.local/bin + автозапуск GNOME
```

Один раз нужен доступ к клавиатурам без root (udev-правило, нужен sudo):

```sh
sudo install -Dm644 evshot/71-evshot.rules /etc/udev/rules.d/71-evshot.rules
sudo udevadm control --reload
sudo udevadm trigger --subsystem-match=input
```

Проверка, что ACL выдан:

```sh
getfacl /dev/input/event17 2>/dev/null | grep hatebyfate
```

## Важно: снять биндинг Print с GNOME

Иначе при закрытом меню сработают оба — `gsd-media-keys` и `evshot`, и
откроются два снимка. Биндинг Print на flameshot убирается так:

```sh
# убрать custom1 из списка custom-keybindings и удалить его настройки
gsettings reset-recursively \
  org.gnome.settings-daemon.plugins.media-keys.custom-keybinding:/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/custom1/
```

После этого Print обслуживает только `evshot`.

## Проверка

```sh
bin/evshot                      # в терминале: сколько устройств нашёл
# в другом окне: правый клик по файлу (меню открыто) → Print
```

В журнале сессии видно запуск:

```sh
journalctl --user -f | grep evshot
```

## Откат

```sh
make uninstall
sudo rm /etc/udev/rules.d/71-evshot.rules
sudo udevadm control --reload && sudo udevadm trigger --subsystem-match=input
```

Биндинг Print на flameshot возвращается в Настройки → Клавиатура →
Собственные сочетания.
