# TimeTool + Rainmeter (v2)

Два скина Rainmeter в едином тёмном стиле для приложения TimeTool (таймер, секундомер и калькулятор времени).

Пока TimeTool запущен (в том числе свёрнут в трей), он поднимает локальный сервер на `http://127.0.0.1:47777/` (только localhost, наружу не светится; если порт занят — пробует следующие до 47786).

## Скины

- **TimeTool** (`TimeTool/TimeTool.ini`) — часы: текущее время `ЧЧ:ММ:СС`, день недели и дата по-русски. Клик по панели открывает приложение TimeTool.
- **TimeTool-Events** (`TimeTool-Events/TimeTool-Events.ini`) — таймер и ближайшие события: крупно показывает таймер, а если таймер не запущен — ближайшее событие с обратным отсчётом; ниже выводится список ближайших событий (до 16 штук) с датой и полным отсчётом «через …». Высота панели автоматически подстраивается под число событий. Клик по панели открывает TimeTool.

Логика скина **TimeTool-Events** — `TimeTool-Events/TimeToolUI.lua` (встроенный Lua Rainmeter, сторонние плагины не нужны). Скин сам находит запущенный экземпляр TimeTool на портах `47777`–`47786` (через `netstat`), раз в секунду читает `/timer.json`, `/events.txt` и `/events.json`. Если TimeTool не запущен, скин показывает «нет связи» и подключается сам, когда приложение появится.

## Требования

- Windows 10/11, Rainmeter 4.5+ (проверено на Rainmeter 5.0).
- TimeTool 1.4.9+ с локальным сервером (`/timer.json`, `/events.txt`, `/events.json`). Для скина **TimeTool-Events** приложение должно быть запущено.

## Установка

1. Скопируйте папки `TimeTool` и `TimeTool-Events` в папку скинов Rainmeter: `C:\Users\<Имя>\Documents\Rainmeter\Skins\`
2. В трее Rainmeter: **Manage Rainmeter** → **Refresh all** (или правый клик по иконке → **Refresh all**).
3. Загрузите нужные скины: `TimeTool\TimeTool.ini` и/или `TimeTool-Events\TimeTool-Events.ini`.

## Настройка

- **Путь к приложению TimeTool** для клика по панели задаётся в начале `.ini` в секции `[Rainmeter]`: `LeftMouseUpAction=["D:\TimeTool v1.5.0.exe"]` — при необходимости замените путь на свой.
- Цвета, шрифт и размеры меняются в секции `[Variables]` соответствующего `.ini`.
- Подписи скина `TimeTool-Events` («через», «нет связи», «Событий нет…», «Время вышло!») — переменные `Txt*` в `[Variables]` его `.ini`.
- Скин `TimeTool-Events` читает локальный сервер TimeTool по адресу `http://127.0.0.1:47777/` (секции `[MeasureTimerValue]`/`[MeasureProbe*]` и `[MeasureEvents]`). Этот порт использует первый запущенный экземпляр TimeTool.

## Эндпоинты сервера (для собственных скинов)

| Путь | Формат | Для чего |
|---|---|---|
| `/` | HTML | страница с отсчётами (автообновление раз в секунду) |
| `/events.json` | JSON | массив `{Name, Next, DaysLeft, Left, Repeat, WeekendShift, Note, Happening, Overdue}` |
| `/events.txt` | текст | `имя\|дд.мм.гггг чч:мм\|осталось` |
| `/timer.json` | JSON | `{IsRunning, IsPaused, Finished, Remaining, Total}` |
| `/timer.txt` | текст | `Таймер\|чч:мм:сс` (или `—`, `Время вышло!`) |

## Проверка вручную

Откройте в браузере `http://127.0.0.1:47777/` — должна быть страница с отсчётами. Если страница не открывается, смотрите `%LOCALAPPDATA%\TimeTool\tray.log` (строка `rainmeter: сервер запущен…`).

> Примечание про кодировку: файлы скинов сохранены в UTF-16 LE (с BOM) — так Rainmeter надёжнее читает кириллицу.
> Если русские строки отображаются крякозяброй — пересохраните `.ini` в UTF-16.

## Источник

Скины взяты из репозитория [neovl4work-cyber/timetool-rainmeter](https://github.com/neovl4work-cyber/timetool-rainmeter) и заменили прежние `TimeTool-WebParser` и `TimeTool-WebView2` (они остались в истории git). Взятую оттуда папку скина в Rainmeter называйте `TimeTool`, чтобы не путать её с папкой приложения.
