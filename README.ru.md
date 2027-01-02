# Zoomies

[![CI](https://github.com/abylkhaiyrov/Zoomies/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/abylkhaiyrov/Zoomies/actions/workflows/ci.yml)
[![Последний релиз](https://img.shields.io/github/v/release/abylkhaiyrov/Zoomies?include_prereleases&label=%D1%80%D0%B5%D0%BB%D0%B8%D0%B7)](https://github.com/abylkhaiyrov/Zoomies/releases)
[![Лицензия: MIT](https://img.shields.io/badge/%D0%BB%D0%B8%D1%86%D0%B5%D0%BD%D0%B7%D0%B8%D1%8F-MIT-blue.svg)](LICENSE)
[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-lightgrey.svg)](#установка)

Пиксельный бегун в строке меню Mac: чем сильнее нагружен компьютер, тем быстрее он бежит. [English version](README.md)

![Кот в строке меню разгоняется с 5% до 100% нагрузки и замедляется обратно](docs/images/zoomies-running.gif)

## Видео

[Посмотреть демо-ролик на 20 секунд](docs/media/zoomies-demo.mp4).

Тур по [странице проекта](website/index.html) с бегунком нагрузки и 3D-котом
([MP4](docs/media/website-tour.mp4)):

![Тур по странице проекта Zoomies](docs/media/website-tour.gif)

## Возможности

- **Три бегуна** (кот, пёс, лошадь), нарисованные по пикселям; пёс и лошадь — по фотографиям Мейбриджа. У каждого свой
  темп.
- **Честная скорость.** Темп следует за нагрузкой по кривой восприятия и меняется плавно; ниже 2 % бегун сидит.
- **Панель:** процессор (график за 60 секунд и три самых загруженных процесса вашей учётной записи), память,
  хранилище, батарея и сеть. Обновляется раз в секунду только пока открыта.
- **Лимиты ИИ** для Codex и Claude Code: несколько аккаунтов сразу и время сброса. Лимит может управлять и скоростью
  бегуна. Подробнее: [AI limits](docs/ai-limits.md).
- **Свои метрики** из небольших JSON-файлов и **свои бегуны** из папок с PNG-кадрами, без перезапуска.
- **Четыре языка:** английский, русский, испанский, китайский (упрощённый).
- **Автопауза** во сне и на заблокированном экране.
- **«Уменьшение движения»** в macOS учитывается: бегун отдыхает, а процент продолжает обновляться.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/menu-ru-dark.png">
  <img alt="Панель Zoomies" src="docs/images/menu-ru-light.png" width="380">
</picture>

## Установка

1. Скачайте `Zoomies-vX.Y.Z.zip` со страницы [Releases](https://github.com/abylkhaiyrov/Zoomies/releases) и распакуйте.
2. Перенесите `Zoomies.app` в `/Applications`.
3. Откройте. Zoomies не нотаризован, поэтому macOS заблокирует первый запуск:
   - macOS 15 и новее: попробуйте открыть приложение, затем в **Системные настройки → Конфиденциальность и
     безопасность** нажмите **Всё равно открыть**.
   - macOS 14: нажмите на приложение правой кнопкой и выберите **Открыть**.
   - Либо выполните `xattr -dr com.apple.quarantine /Applications/Zoomies.app`.

Нужна macOS 14 или новее, Apple Silicon или Intel. SHA-256 каждого архива указан в описании релиза.

У релизов новее 1.3.1 есть также аттестация происхождения сборки. С [GitHub CLI](https://cli.github.com) можно
проверить, что архив собран этим репозиторием:

```sh
gh attestation verify Zoomies-vX.Y.Z.zip --repo abylkhaiyrov/Zoomies
```

## Свои бегуны и метрики

Бегун — это папка с PNG-кадрами высотой 36 px (и необязательными кадрами покоя и @1x) в
`~/Library/Application Support/Zoomies/Runners/`. Метрика — JSON-файл в `~/Library/Application Support/Zoomies/Metrics/`.
Zoomies только читает эти файлы и никогда не запускает скрипты. Форматы: [бегуны](docs/runner-format.md),
[метрики](docs/metrics-format.md) и [схема](schemas/metrics.schema.json).

Скрипт, который сообщает о заполнении диска (`docs/examples/disk-metric.sh`). Запустите его один раз, и метрика
появится в панели, либо отдайте launchd раз в минуту с [этим plist](docs/examples/com.example.zoomies-disk.plist):

```sh
#!/bin/bash
set -euo pipefail
DIR="$HOME/Library/Application Support/Zoomies/Metrics"
mkdir -p "$DIR"
used=$(df -k / | awk 'NR == 2 { gsub("%", "", $5); print $5 }')
now=$(date +%Y-%m-%dT%H:%M:%S%z | sed -E 's/([+-][0-9]{2})([0-9]{2})$/\1:\2/')
tmp="$DIR/.disk.tmp"
printf '{"schemaVersion":1,"metrics":[{"id":"disk-used","title":"Disk used","value":%s,"max":100,"unit":"%%","updatedAt":"%s","ttl":300}]}\n' "$used" "$now" > "$tmp"
mv "$tmp" "$DIR/disk.json"
```

## Приватность

Zoomies читает системные счётчики (процессор, память, диск, батарея, счётчики байт сети), имена и процессорное время
ваших процессов, пока открыта панель, и файлы в своей папке. В нём нет телеметрии. В сеть он может выходить только из-за трёх настроек, все по умолчанию выключены.

**Показывать лимиты Codex** и **Показывать лимиты Claude** запускают на Mac программы `codex` и `claude`, а они
запрашивают ваши лимиты у OpenAI и Anthropic со своим входом. Токены Zoomies не видит.

Настройка **Показывать внешний IP**. Если включить её и открыть панель, Zoomies отправит один HTTPS-запрос на `api.ipify.org` (не
чаще раза в 5 минут, таймаут 3 секунды) и покажет полученный адрес. Этот сервис видит ваш внешний IP-адрес, как любой сайт,
который вы открываете, и только пока настройка включена. Больше ничего с вашего Mac не уходит.

При первом включении лимитов Zoomies показывает найденную программу и точную команду и ничего не включает без вашего
согласия. Все настройки, команды и адреса: [docs/privacy.md](docs/privacy.md) (на английском).

## Производительность

Release-сборка, Apple M2 Pro, macOS 26, замер через `proc_pid_rusage`:

| Показатель | Результат |
| ---------- | --------- |
| CPU, спокойная система | 0,22 % |
| CPU, система под тяжёлой нагрузкой | 0,24 % |
| Пробуждения, спокойная система / под нагрузкой | 5,4 / 16,5 в секунду |
| Память (footprint) | 12,3 МБ |
| Приложение / универсальный бинарник / архив | 1,35 МБ / 1,20 МБ / 0,61 МБ |

## Известные ограничения

- На нескольких дисплеях строка меню может быть светлой на одном и тёмной на другом. Цвет значка выбирается по строке
  меню, которую система сообщает для него, поэтому на другом дисплее контраст может быть ниже.
- `leaks` перечисляет около 290 мелких утечек (14 КБ, постоянных) в системных XPC-соединениях
  `com.apple.linkd.autoShortcut`, которые создаёт AppKit; кода Zoomies среди них нет.
- В топе процессов на панели видны только ваши. Без прав администратора приложение не может прочитать процессорное время
  чужих процессов, поэтому системных служб вроде `WindowServer` там нет. Проценты считаются от всего Mac, а «Мониторинг
  системы» принимает за 100 % одно ядро.

## Сборка из исходников

Нужен Xcode 26.6 или новее. Проект генерируется из [`project.yml`](project.yml) с помощью
[XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`, затем `xcodegen generate`).

```sh
git clone https://github.com/abylkhaiyrov/Zoomies.git
cd Zoomies
xcodebuild -project Zoomies.xcodeproj -scheme Zoomies -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build build
open build/Build/Products/Release/Zoomies.app
```

Тесты: `cd Packages/ZoomiesCore && swift test`. Отладочная сборка понимает `--demo` (выдуманные значения, ничего
настоящего не читается и не пишется); `scripts/demo-images.sh` использует его для картинок в `docs/images/`. О рисунках
бегунов см. [docs/runner-art.md](docs/runner-art.md). Устройство папок, страницы проекта и ролика описано в
[docs/architecture.md](docs/architecture.md) (на английском).

## Лицензия

[MIT](LICENSE). Кадры бегунов — оригинальные пиксельные рисунки; позы пса и лошади — по фотографиям Эдварда
Мейбриджа (общественное достояние).
