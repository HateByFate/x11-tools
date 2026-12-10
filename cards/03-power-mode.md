# 03. Питание: десктоп вместо ноутбука

**Проблема.** «Настройки → Питание» и меню справа сверху выглядят как на
ноутбуке: режимы производительности, батарейные таймауты, автопереход в сон.
Машина — настольный ПК, батареи нет.

**Статус:** идея. **Риск:** низкий–средний (сначала gsettings, патч панели —
потом). **Факты:** 2026-12-10.

## Факты (проверено)

- `hostnamectl`: `Chassis: desktop`; `/sys/class/power_supply` пуст — батареи нет.
- `power-profiles-daemon 0.30-1.1` активен; `powerprofilesctl get` → `performance`;
  доступны `performance`, `balanced`, `power-saver` (драйвер `intel_pstate`).
- gsd power: `sleep-inactive-ac-type 'nothing'`, `sleep-inactive-ac-timeout 7200`
  (при `nothing` не действует), `sleep-inactive-battery-timeout 900` /
  `...-battery-type 'suspend'` (на десктопе мертвы),
  `power-saver-profile-on-low-battery true`, `idle-dim false`,
  `power-button-action 'suspend'`.
- `org.gnome.desktop.session idle-delay 0` — экран сам не гаснет.
- Быстрые настройки показывают слайдер «Режим питания» (см. карточку 04).

## Что хотим

- В «Питании» нет батарейных пунктов и «автоматического перехода в спящий режим».
- Осмысленный режим по умолчанию: «Сбалансированный» (или явно
  «Производительность» — решить и записать почему).
- Кнопка питания делает то, что ожидается: «Спросить» или выключить, а не
  мгновенный suspend.
- Ничего не засыпает и не затемняется само.

## Варианты

**A. Только конфиг (сейчас).**

```sh
powerprofilesctl set balanced
gsettings set org.gnome.settings-daemon.plugins.power power-saver-profile-on-low-battery false
gsettings set org.gnome.settings-daemon.plugins.power power-button-action 'interactive'
```

Ничего не пересобирается, откат — вернуть значения. Но пункты панели не исчезнут:
GNOME рисует то, что даёт UPower/PPD.

**B. Патч панели `cc-power-panel` в `gnome-control-center`.**
Прятать строки про батарею и автосон, когда у UPower нет устройств; убрать или
переименовать «Режим питания», если PPD на десктопе не нужен. Файлы подтвердить по
исходнику: `panels/power/cc-power-panel.c/.ui`, `po/ru.po`. Тот же пакет, что в
карточке 01, — делать одной сборкой и одним `hold`.

**C. Отключить `power-profiles-daemon` (`systemctl mask` + stop).**
«Режим питания» исчезнет из панели и быстрых настроек, останется governor ОС.
Не рекомендую: теряем управление профилями, а на десктопе `performance` бывает
нужен; откат есть, но это лечение симптома.

**Решение:** A сейчас; B — вместе с патчем 01 (один форк `gnome-control-center`).

## Проверка

```sh
powerprofilesctl get
gsettings get org.gnome.settings-daemon.plugins.power power-button-action
gsettings get org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type
```

Визуально: в «Питании» нет батареи и автосна; в быстрых настройках — понятный
режим; suspend не срабатывает после простоя (проверить, оставив ПК на час).

## Откат

`gsettings set ...` обратно; при патче —
`sudo apt install --reinstall gnome-control-center` (снять hold перед этим).

## Чеклист

- [ ] Решить режим по умолчанию (balanced/performance) и записать причину
- [ ] Применить вариант A, проверить простой и кнопку питания
- [ ] Прочитать `panels/power/` в исходнике 48.4, уточнить условия скрытия
- [ ] Решить, входит ли патч панели в сборку 01
- [ ] Проверить, что автосон не появился после обновления GNOME
