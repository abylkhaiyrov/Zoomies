# Zoomies

[![CI](https://github.com/abylkhaiyrov/Zoomies/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/abylkhaiyrov/Zoomies/actions/workflows/ci.yml)
[![Последний релиз](https://img.shields.io/github/v/release/abylkhaiyrov/Zoomies?include_prereleases&label=%D1%80%D0%B5%D0%BB%D0%B8%D0%B7)](https://github.com/abylkhaiyrov/Zoomies/releases)
[![Лицензия: MIT](https://img.shields.io/badge/%D0%BB%D0%B8%D1%86%D0%B5%D0%BD%D0%B7%D0%B8%D1%8F-MIT-blue.svg)](LICENSE)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-lightgrey.svg)](#требования)

Маленький бегун в строке меню macOS: чем сильнее нагружен Mac, тем быстрее бежит кот. [English version](README.md)

![Кот в строке меню разгоняется с 5% до 100% нагрузки и замедляется обратно](docs/images/zoomies-running.gif)

## Возможности

- **Бегуны.** Кот, пёс и лошадь, нарисованные специально для проекта. Скорость анимации следует за загрузкой
  процессора, памяти или вашей собственной метрикой.
- **Метрики.** Клик по бегуну открывает панель: процессор (с графиком за 60 секунд), память, хранилище, батарея, сеть
  и ваши метрики. Пока панель открыта, данные обновляются раз в секунду, а закрытая она ничего не стоит.
- **Свои метрики.** Любой скрипт пишет небольшой JSON-файл; Zoomies показывает его и может даже управлять по нему
  скоростью бегуна.
- **Свои бегуны.** Положите папку с PNG-кадрами в нужное место, и бегун появится в меню без перезапуска.
- **Четыре языка.** Английский, русский, испанский и китайский (упрощённый).
- **Автопауза.** Анимация останавливается во сне, при выключенном дисплее и на заблокированном экране, а в режиме
  энергосбережения замедляется.

## Скриншоты

|                    Светлая тема                    |                    Тёмная тема                    |
| :------------------------------------------------: | :-----------------------------------------------: |
| ![Меню, светлая тема](docs/images/menu-ru-light.png) | ![Меню, тёмная тема](docs/images/menu-ru-dark.png) |

Три встроенных бегуна в строке меню (светлой и тёмной):

![Кот, пёс и лошадь на светлой строке меню](docs/images/menubar-runners-light.png)
![Кот, пёс и лошадь на тёмной строке меню](docs/images/menubar-runners-dark.png)

Скриншоты сделаны в демо-режиме, который есть только в отладочной сборке, с выдуманными числами (см.
[Сборка из исходников](#сборка-из-исходников)).

## Установка

1. Скачайте `Zoomies-vX.Y.Z.zip` со страницы [Releases](https://github.com/abylkhaiyrov/Zoomies/releases) и распакуйте.
2. Перенесите `Zoomies.app` в `/Applications`.
3. Откройте приложение. Zoomies не нотаризован, поэтому при первом запуске macOS предупредит о неизвестном
   разработчике. Нажмите на приложение правой кнопкой и выберите **Открыть** либо снимите флаг карантина:

   ```sh
   xattr -dr com.apple.quarantine /Applications/Zoomies.app
   ```

   В macOS 15 и новее пункта «Открыть» по правому клику может не быть: используйте **Системные настройки →
   Конфиденциальность и безопасность → Всё равно открыть** или команду выше.

SHA-256 каждого архива указан в описании релиза.

## Требования

macOS 14 Sonoma или новее, Apple Silicon или Intel (приложение универсальное).

## Свои бегуны

Бегун — это папка с PNG-кадрами (высота 36 px, прозрачный фон, от 2 до 32 кадров) и необязательным `manifest.json`:

```
~/Library/Application Support/Zoomies/Runners/fox/
  manifest.json
  frame_0.png  frame_1.png  …  frame_N.png
```

```json
{
  "id": "fox",
  "name": { "en": "Fox", "ru": "Лиса", "es": "Zorro", "zh-Hans": "狐狸" },
  "template": true,
  "speedFactor": 1.0,
  "author": "you"
}
```

`template: true` позволяет системе перекрашивать чёрные кадры под светлую и тёмную строку меню. Полный формат и
ограничения: [docs/runner-format.md](docs/runner-format.md).

## Свои метрики

Скрипт пишет JSON-файл в `~/Library/Application Support/Zoomies/Metrics/`; Zoomies следит за папкой и только читает
файлы (скрипты он никогда не запускает). Схема: [schemas/metrics.schema.json](schemas/metrics.schema.json):

```json
{
  "schemaVersion": 1,
  "metrics": [
    {
      "id": "build-queue",
      "title": "Очередь сборки",
      "value": 4,
      "max": 10,
      "unit": "задач",
      "level": "normal",
      "updatedAt": "2026-12-21T12:00:00+05:00",
      "ttl": 600
    }
  ]
}
```

Обязательны `id` и `title`; `max` позволяет метрике управлять бегуном (нагрузка = `value / max`); `level` принимает
`normal`, `warning` или `critical`; метрика старше `ttl` секунд отображается серой.

Пример скрипта, который сообщает о заполнении диска и запускается launchd раз в минуту (`~/bin/zoomies-disk.sh`):

```sh
#!/bin/bash
set -euo pipefail
DIR="$HOME/Library/Application Support/Zoomies/Metrics"
mkdir -p "$DIR"
used=$(df -k / | awk 'NR == 2 { gsub("%", "", $5); print $5 }')
tmp="$DIR/.disk.tmp"
printf '{"schemaVersion":1,"metrics":[{"id":"disk-used","title":"Диск занят","value":%s,"max":100,"unit":"%%","ttl":300}]}\n' "$used" > "$tmp"
mv "$tmp" "$DIR/disk.json"
```

`~/Library/LaunchAgents/com.example.zoomies-disk.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>com.example.zoomies-disk</string>
  <key>ProgramArguments</key>
  <array><string>/bin/bash</string><string>/Users/YOU/bin/zoomies-disk.sh</string></array>
  <key>StartInterval</key><integer>60</integer>
  <key>RunAtLoad</key><true/>
</dict>
</plist>
```

```sh
chmod +x ~/bin/zoomies-disk.sh
launchctl load ~/Library/LaunchAgents/com.example.zoomies-disk.plist
```

Подробнее (уровни, устаревшие метрики, безопасная запись): [docs/metrics-format.md](docs/metrics-format.md).

## Приватность

Zoomies не открывает сетевых соединений, в нём нет телеметрии и аналитики. Всё, что он показывает, читается локально:
системные счётчики (процессор, память, диск, батарея, счётчики байт сетевого интерфейса) и файлы в его собственной
папке. Ничего не покидает ваш Mac. Код достаточно мал, чтобы проверить это самому.

## Производительность

Замеры на Apple M2 Pro, macOS 26, Release-сборка, через `proc_pid_rusage`:

| Показатель                                    | Результат                      | Цель           |
| --------------------------------------------- | ------------------------------ | -------------- |
| CPU, система в простое                        | 0,20–0,30 %                    | ≤ 0,3 %        |
| CPU, система под нагрузкой (бегун на максимуме) | 0,6 %                        | ≤ 1 %          |
| Пробуждения, простой                          | 6,4–7,0 в секунду              | ≤ 8            |
| Пробуждения, экран заблокирован (пауза)       | 0,1 в секунду                  | —              |
| Память (footprint)                            | 12,5 МБ                        | ≤ 25 МБ        |
| Рост памяти за 1 час                          | +0,06 МБ (12,53 → 12,59)                 | ≤ 2 МБ/24 ч    |
| Утечки по `leaks`                             | 0 своих; 3 системных XPC-цикла (14 КБ), число не растёт                     | 0 от Zoomies   |
| Размер приложения / бинарника / архива        | 1,25 МБ / 1,11 МБ / 0,55 МБ    | ≤ 5 МБ         |

## Известные ограничения

- **Несколько дисплеев.** Если обои разные, строка меню может быть светлой на одном дисплее и тёмной на другом.
  Zoomies выбирает цвет значка по внешнему виду строки меню, который система сообщает для его элемента, поэтому на
  другом дисплее контраст значка может быть ниже.
- **Нет нотаризации.** О первом запуске см. [Установка](#установка).
- **`leaks` показывает системные объекты.** В macOS 26 `leaks` перечисляет около 290 мелких утечек (14 КБ, со временем не растут) в системных XPC-соединениях `com.apple.linkd.autoShortcut`, которые создаёт AppKit; кода Zoomies среди них нет.

## Сборка из исходников

Нужен Xcode 26.6 или новее (версия, которую использует CI; минимальная система для запуска — macOS 14).

```sh
git clone https://github.com/abylkhaiyrov/Zoomies.git
cd Zoomies
xcodebuild -project Zoomies.xcodeproj -scheme Zoomies -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build build
open build/Build/Products/Release/Zoomies.app
```

`Zoomies.xcodeproj` генерируется из [`project.yml`](project.yml) с помощью [XcodeGen](https://github.com/yonaskolb/XcodeGen).
Правьте `project.yml`, а не `.pbxproj` вручную, и пересоздавайте проект (CI падает, если проект не синхронизирован):

```sh
brew install xcodegen     # CI использует 2.49.1: scripts/install-xcodegen.sh
xcodegen generate
```

Тесты слоя логики: `cd Packages/ZoomiesCore && swift test`.

Отладочная сборка понимает `--demo`: выдуманные значения метрик, IP `192.168.1.10` и пример своей метрики, при этом
настоящие настройки и файлы не затрагиваются. `scripts/demo-images.sh` использует его, чтобы пересоздать
`docs/images/`. В Release-сборку этот код не попадает, CI это проверяет.

Логи смотрите в Console.app по подсистеме `com.abylkhaiyrov.zoomies`. Автопауза видна в категории `engine` как
`paused: screenLocked` (или `systemSleep`, `displaySleep`) и `resumed`.

## Лицензия

[MIT](LICENSE). Кадры кота, пса и лошади — оригинальные рисунки, сделанные для этого проекта.
