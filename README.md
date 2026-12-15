# MPScribe

[![Язык — Русский](https://img.shields.io/badge/Язык-Русский-2463EB)](README.ru.md)

Local audio and video transcription for Apple silicon Macs. Choose a model, drop files into the queue, and read the result in the same window. MPScribe saves a UTF-8 text file beside each recording or in a folder of your choice.

## Alpha 0.1

- Queue multiple files with drag and drop or **⌘O**.
- Choose a model for each batch of files.
- Open the exported TXT or reveal it in Finder. Repeated exports get numbered filenames.
- Remove selected waiting or finished tasks with Delete. The source files and exports stay on disk.

The queue lives in memory. Paragraph breaks are approximate.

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

## Local benchmarks

Apple M3 Max · 36 GB · 3 recordings · 9 runs. Transcription time in seconds after model loading and audio preparation.

| Model | 1:12 | 4:39 | 8:32 |
|---|---:|---:|---:|
| GigaAM v4 RNN-T | 0.95 | 3.73 | 6.92 |
| Parakeet TDT 0.6B v3 | 1.31 | 4.42 | 10.15 |
| Whisper large-v3-turbo | 1.79 | 7.62 | 15.48 |

Word sequence similarity across five transcripts of the 8:32 recording. Accuracy against a verified transcript was not measured.

| Model | Premiere Pro | Buzz |
|---|---:|---:|
| GigaAM v4 RNN-T | 70.7% | 73.5% |
| Parakeet TDT 0.6B v3 | 67.0% | 71.3% |
| Whisper large-v3-turbo | 64.5% | 78.8% |

## Planned features

Model management, speaker separation, side-by-side comparison, and a standalone DMG are on the [roadmap](ROADMAP.md). Optional Adobe Premiere Pro features will require each user to have their own active Creative Cloud subscription that includes Premiere Pro.

For Russian-language audio and video, MPScribe includes GigaAM v4, a model developed in Russia that handled interviews well in our tests. The current build produces lowercase text without punctuation. This alpha also configures Whisper for Russian, while Parakeet supports multiple languages.
