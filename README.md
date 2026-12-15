# MPScribe

[![Язык — Русский](https://img.shields.io/badge/Язык-Русский-2463EB)](README.ru.md)

Local audio and video transcription for Apple silicon Macs. Choose a model, drop files into the queue, and read the result in the same window. MPScribe saves a UTF-8 text file beside each recording or in a folder of your choice.

## Alpha 0.1

- Queue multiple files with drag and drop or **⌘O**.
- Choose GigaAM v4 for Russian speech, Whisper large-v3-turbo in Russian mode, or multilingual Parakeet TDT 0.6B v3.
- Open the exported TXT or reveal it in Finder. Repeated exports get numbered filenames.
- Remove selected waiting or finished tasks with Delete. The source files and exports stay on disk.

The queue lives in memory. GigaAM currently produces lowercase text without punctuation. Paragraph breaks are approximate.

## Developer build

Requires an Apple silicon Mac, macOS 14 or later, Xcode Command Line Tools, Python 3.12, and FFmpeg at `/usr/local/bin/ffmpeg`. Run these commands from the repository root. Download only the models you plan to use.

```sh
python3.12 -m venv benchmarks/.venv
benchmarks/.venv/bin/python -m pip install -r requirements.txt
benchmarks/.venv/bin/hf download AleksTheBorsh/sherpa-onnx-nemo-transducer-gigaam-v4-ru-int8 --revision 13ba67e04f106aa9d2b04dab2be104531bd29967 --local-dir benchmarks/models/giga
benchmarks/.venv/bin/hf download mlx-community/whisper-large-v3-turbo --revision a4aaeec0636e6fef84abdcbe3544cb2bf7e9f6fb --local-dir benchmarks/models/whisper
benchmarks/.venv/bin/hf download mlx-community/parakeet-tdt-0.6b-v3 --revision ed2b7e8c15f9aaa0b5772e2efb986255eaef7e15 --local-dir benchmarks/models/parakeet
bash build.sh
open build/MPScribe.app
```

Keep the app in the build directory for this alpha. It uses the local Python environment and model files under benchmarks. Installation downloads dependencies and model weights. Transcription runs offline.

## Planned features

Model management, speaker separation, side-by-side comparison, and a standalone DMG are on the [roadmap](ROADMAP.md). Optional Adobe Premiere Pro features will require each user to have their own active Creative Cloud subscription that includes Premiere Pro.
