# MPScribe

[![Language — English](https://img.shields.io/badge/Language-English-2463EB)](README.md)

Локальная расшифровка аудио и видео на Mac с чипом Apple. Выберите модель и перетащите файлы в очередь. Текст появится в том же окне и сохранится в TXT рядом с записью или в выбранной папке.

## Альфа 0.1

- Добавляйте несколько файлов перетаскиванием или сочетанием **⌘O**.
- Выбирайте модель для каждой партии файлов.
- Открывайте TXT или переходите к нему в Finder. Повторный экспорт получает номер в имени файла.
- Клавиша Delete убирает из очереди выделенные ожидающие и завершённые задания. Записи и готовые тексты остаются на диске.

Очередь хранится в памяти. Границы абзацев приблизительные.

## Сборка для разработчиков

Потребуются Mac с чипом Apple, macOS 14 или новее, Xcode Command Line Tools, Python 3.12 и FFmpeg в `/usr/local/bin/ffmpeg`. Выполните команды из корня проекта. Скачайте только нужные модели.
```sh
python3.12 -m venv benchmarks/.venv
benchmarks/.venv/bin/python -m pip install -r requirements.txt
benchmarks/.venv/bin/hf download AleksTheBorsh/sherpa-onnx-nemo-transducer-gigaam-v4-ru-int8 --revision 13ba67e04f106aa9d2b04dab2be104531bd29967 --local-dir benchmarks/models/giga
benchmarks/.venv/bin/hf download mlx-community/whisper-large-v3-turbo --revision a4aaeec0636e6fef84abdcbe3544cb2bf7e9f6fb --local-dir benchmarks/models/whisper
benchmarks/.venv/bin/hf download mlx-community/parakeet-tdt-0.6b-v3 --revision ed2b7e8c15f9aaa0b5772e2efb986255eaef7e15 --local-dir benchmarks/models/parakeet
bash build.sh
open build/MPScribe.app
```

В этой версии оставьте приложение в папке build. Оно использует локальное окружение Python и модели из benchmarks. Интернет нужен для установки зависимостей и весов. Распознавание работает локально.

## Локальные замеры

Apple M3 Max · 36 ГБ · 3 записи · 9 прогонов. Время распознавания в секундах после загрузки модели и подготовки аудио.

| Модель | 1:12 | 4:39 | 8:32 |
|---|---:|---:|---:|
| GigaAM v4 RNN-T | 0,95 | 3,73 | 6,92 |
| Parakeet TDT 0.6B v3 | 1,31 | 4,42 | 10,15 |
| Whisper large-v3-turbo | 1,79 | 7,62 | 15,48 |

Сходство пяти расшифровок записи 8:32 по общей последовательности слов. Точность распознавания по эталону не измерялась.

| Модель | Premiere Pro | Buzz |
|---|---:|---:|
| GigaAM v4 RNN-T | 70,7% | 73,5% |
| Parakeet TDT 0.6B v3 | 67,0% | 71,3% |
| Whisper large-v3-turbo | 64,5% | 78,8% |

## Дальнейшие планы

В [плане разработки](ROADMAP.md) предусмотрены управление моделями, разделение голосов, сравнение текстов и самостоятельная сборка DMG. Для дополнительных функций Adobe Premiere Pro каждому пользователю потребуется собственная действующая подписка Creative Cloud с доступом к Premiere Pro.

Для аудио и видео на русском языке доступна российская модель GigaAM v4. В наших тестах она хорошо справилась с русскоязычными интервью. Текущая сборка выводит текст строчными буквами без пунктуации. В этой альфа-версии Whisper настроен на русский язык, а Parakeet поддерживает несколько языков.
