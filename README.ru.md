# Zoomies

Маленький бегун для строки меню macOS. В строке меню бежит кошка (или собака, или лошадь), и чем усерднее работает Mac,
тем быстрее она бежит. Клик открывает меню с CPU, памятью, диском и батареей, а ещё с вашими собственными метриками.

[English version](README.md)

- Нативное приложение на Swift/AppKit: без сторонних зависимостей, без сети, без телеметрии.
- Экономно: два таймера (кадры и опрос CPU) с допуском на отклонение, кадры декодируются один раз, во сне и при
  блокировке экрана всё останавливается.
- Расширяется без пересборки: свои [бегуны](docs/runner-format.md) и [метрики](docs/metrics-format.md) добавляются
  файлами в папку.
- Интерфейс на английском, русском, испанском и китайском (упрощённом).

Нужна macOS 14 Sonoma или новее (Apple Silicon и Intel).

## Установка

1. Скачайте `Zoomies-vX.Y.Z.zip` из [Releases](https://github.com/abylkhaiyrov/Zoomies/releases) и распакуйте.
2. Перенесите `Zoomies.app` в `/Applications` и откройте.

Приложение не нотаризовано, поэтому при первом запуске macOS предупредит о неизвестном разработчике. Откройте его через
правый клик → **Открыть** или снимите флаг карантина:

```sh
xattr -dr com.apple.quarantine /Applications/Zoomies.app
```

## Использование

Клик по бегуну открывает меню:

| Пункт                         | Что делает                                                                       |
| ----------------------------- | -------------------------------------------------------------------------------- |
| CPU / Память / Диск / Батарея | Текущие значения (батарея скрыта, если её нет)                                   |
| Мои метрики                   | Ваши метрики из JSON-файлов; если файл с ошибкой, есть список **Ошибки**         |
| Бегун                         | Кошка, собака, лошадь или ваш бегун                                              |
| Источник скорости             | От чего зависит скорость: CPU (по умолчанию), память или своя метрика            |
| Показывать %                  | Показывать нагрузку рядом с бегуном                                              |
| Открыть папку Zoomies         | Открывает `~/Library/Application Support/Zoomies`                                |
| Настройки…                    | Границы скорости, язык, автозапуск                                               |

## Свой бегун

Положите папку с PNG-кадрами (высота 36 px) и необязательным `manifest.json` в
`~/Library/Application Support/Zoomies/Runners/`. Бегун сразу появится в меню.
Подробности: [docs/runner-format.md](docs/runner-format.md).

## Своя метрика

Пусть ваш скрипт записывает JSON-файл в `~/Library/Application Support/Zoomies/Metrics/`:

```json
{
  "schemaVersion": 1,
  "metrics": [{ "id": "build-queue", "title": "Очередь сборки", "value": 3, "max": 10 }]
}
```

Подробности, JSON Schema и пример для launchd: [docs/metrics-format.md](docs/metrics-format.md).
Zoomies только читает эти файлы и сам ничего не запускает.

## Сборка из исходников

Нужен Xcode 26.6 или новее (версия из CI; целевая ОС — macOS 14).

```sh
git clone https://github.com/abylkhaiyrov/Zoomies.git
cd Zoomies
xcodebuild -project Zoomies.xcodeproj -scheme Zoomies -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build build
open build/Build/Products/Release/Zoomies.app
```

Тесты логики (`ZoomiesCore`):

```sh
cd Packages/ZoomiesCore && swift test
```

Полезные скрипты: `scripts/render-runners.sh` (SVG → PNG-кадры), `scripts/check-size.sh` (бюджет размера),
`scripts/check-translations.py` (переводы на все 4 языка), `scripts/check-coverage.py`,
`scripts/check-png-optimized.sh`.
Логи смотрите в Console.app по subsystem `com.abylkhaiyrov.zoomies`. Автопауза видна в категории `engine`:
`paused: screenLocked` (или `systemSleep`, `displaySleep`) и `resumed`.

## Пересоздание Xcode-проекта

`Zoomies.xcodeproj` генерируется из [`project.yml`](project.yml) утилитой [XcodeGen](https://github.com/yonaskolb/XcodeGen).
Правьте `project.yml` (например, чтобы добавить параметр сборки), а не `.pbxproj` вручную. Новые исходники внутри
`Zoomies/` подхватываются автоматически.

```sh
brew install xcodegen      # в CI закреплена 2.49.1: scripts/install-xcodegen.sh
xcodegen generate
```

CI заново генерирует проект и падает, если результат отличается от закоммиченного, поэтому коммитьте обновлённый
`Zoomies.xcodeproj` вместе с изменением `project.yml`.

## Лицензия

[MIT](LICENSE). Кадры кошки, собаки и лошади нарисованы специально для проекта.
