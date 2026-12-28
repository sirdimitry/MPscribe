# MPScribe

[![Язык — Русский](https://img.shields.io/badge/Язык-Русский-2463EB)](README.ru.md)

**[Download MPScribe 0.6.4 for Mac · DMG](https://github.com/sirdimitry/MPscribe/releases/download/v0.6.4/MPScribe-0.6.4-arm64.dmg)** · [@sirdimitry](https://github.com/sirdimitry)

**[Download Android 0.1.3 Preview — APK](https://github.com/sirdimitry/MPscribe/releases/download/v0.6.4/MPScribe-0.1.3.apk)** · [Android source and build instructions](android/README.md)

Local audio and video transcription for Apple silicon Macs. Choose a model, drop files into the queue, and read the result in the same window. MPScribe saves a UTF-8 text file beside each recording or in a folder of your choice.

![MPScribe](docs/mpscribe.png)

## Alpha 0.6

- Queue multiple files with drag and drop or **⌘O**.
- Click a word to cue the recording without playing it. Press Space in the queue or transcript to play or pause.
- Choose a model for each batch of files.
- Open the exported TXT or reveal it in Finder. Repeated exports get numbered filenames.
- Remove selected waiting or finished tasks with Delete. The source files and exports stay on disk.

The queue persists across launches. You can cancel and retry jobs. After an interrupted transcription, check the export folder before retrying. Paragraph breaks are approximate.

## Editing and export

Choose GigaAM v4 E2E for punctuation and capitalization. Speaker separation is off by default. Turn it on or off in Settings (⌘,) before adding files. The choice applies to new jobs and is shared with the model catalog. Speaker labels are estimates. Review the assignments in the editor and rename a speaker once for the entire recording.

New jobs save a local draft. Export edits as TXT, Markdown with bold speaker names, or SRT with estimated timing. The initial TXT stays as exported until you explicitly replace it. Older jobs retain their TXT viewer.

## Compare transcripts

Compare a draft with a second local model or a timed Premiere Pro TXT export. Review highlighted differences, listen to the original clip, and use another model on just that passage. Accepting a suggestion updates the draft. Check adjacent segments when boundaries differ.

## Public links and folders

Paste one or more public links directly into the main window with **⌘V**. Use **⌘L** to enter links manually. In a folder, check the recordings you want and review the available download options and sizes before confirming. Yandex Disk previews may include a smaller stream. Google Drive, Mail Cloud and Nextcloud support is experimental. Availability depends on sharing permissions and the provider’s public page.

Linked recordings are cached locally for replay. TXT files go to Documents/MPScribe or your chosen output folder. The status bar shows the current operation and queue counts. A percentage appears when the engine reports measurable progress.

## Install from a DMG

Requires an Apple Silicon Mac with macOS 14 or later. Open the DMG, drag MPScribe into Applications and launch it there. Download only the models you want from the catalog. Python and FFmpeg are bundled.

**If macOS cannot verify the developer**, the build is ad hoc signed without Apple notarization. If you trust the source, try opening MPScribe once, then go to **System Settings → Privacy & Security**. Scroll to **Security**, click **Open Anyway** next to MPScribe and confirm. The button is available for about an hour. Stop if macOS reports malware or a damaged file. [Apple support](https://support.apple.com/guide/mac-help/mh40616/mac).

## Developer build

Requires an Apple silicon Mac, macOS 14 or later, Xcode Command Line Tools and uv. These commands use `~/Documents/MPscribe`. Skip cloning if you already have the project.

```sh
git clone https://github.com/sirdimitry/MPscribe.git "$HOME/Documents/MPscribe"
```

Build and launch from any Terminal directory

```sh
cd "$HOME/Documents/MPscribe" && bash setup.sh && bash build.sh && open build/MPScribe.app
```

To reopen the built app, run

```sh
open "$HOME/Documents/MPscribe/build/MPScribe.app"
```
Package the built app as a DMG

```sh
cd "$HOME/Documents/MPscribe" && bash packaging/dmg.sh
```


Download the models you need from the model catalog. Downloads resume automatically and files are verified with SHA-256. Models and the queue live in ~/Library/Application Support/MPScribe. The build includes FFmpeg. Transcription runs offline.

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

## Adobe Speech to Text

The private MPScribe 0.7 build can connect to **Adobe Speech to Text** through Premiere Pro. Each user needs an **active Adobe Creative Cloud subscription that includes Premiere Pro**. The public 0.6.3 release supports importing Premiere transcripts as TXT files for comparison.

For Russian-language audio and video, MPScribe includes GigaAM v4, a model developed in Russia that handled interviews well in our tests. The original RNN-T variant outputs lowercase text without punctuation. This alpha also configures Whisper for Russian, while Parakeet supports multiple languages.
