# MPScribe

[![Language — English](https://img.shields.io/badge/Language-English-2463EB)](README.md)

Локальная расшифровка аудио и видео на Mac с чипом Apple. Выберите модель и перетащите файлы в очередь. Текст появится в том же окне и сохранится в TXT рядом с записью или в выбранной папке.

## Альфа 0.1

- Добавляйте несколько файлов перетаскиванием или сочетанием **⌘O**.
- Выбирайте GigaAM v4 для русской речи, Whisper large-v3-turbo в режиме русского языка или многоязычную Parakeet TDT 0.6B v3.
- Открывайте TXT или переходите к нему в Finder. Повторный экспорт получает номер в имени файла.
- Клавиша Delete убирает из очереди выделенные ожидающие и завершённые задания. Записи и готовые тексты остаются на диске.

Очередь хранится в памяти. Текущая версия GigaAM выдаёт текст строчными буквами без пунктуации. Границы абзацев приблизительные.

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

## Дальнейшие планы

В [плане разработки](ROADMAP.md) предусмотрены управление моделями, разделение голосов, сравнение текстов и самостоятельная сборка DMG. Для дополнительных функций Adobe Premiere Pro каждому пользователю потребуется собственная действующая подписка Creative Cloud с доступом к Premiere Pro.
