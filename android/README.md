# MPScribe Android (preview, 0.1.3)

Independent application for Android 8+. Mac project unchanged. Receive audio via Android ACTION_SEND or Storage Access Framework, decode Opus/OGG and supported audio using MediaCodec, process only on-device, edit result, share text via Telegram's existing chat picker. No Telegram bot, login, microphone, contacts or storage permission. Application only contacts Hugging Face when a user explicitly downloads a model. Model files pinned by revision and SHA-256. No models bundled. Native Sherpa-ONNX 2.0.4 is official release AAR verified by publisher digest, Apache-2.0. GigaAM v4 (MIT upstream, CTC E2E RU/EN, published digest from Sherpa documentation), NVIDIA Parakeet TDT 0.6B v3 (CC BY 4.0), OpenAI Whisper large-v3-turbo (MIT). Downloaded model files stay in app-private storage.
Development APK is signed with the project development key; it is a preview, not a Play Store production release. The signing key and locally downloaded models are intentionally excluded from Git. Version 0.1.3 adds a clickable author-profile link and obtains the displayed version from package metadata.



## Build from source

The PowerShell build script uses Java, Android SDK platform 36 and build-tools 36.1.0, Kotlin stdlib 2.2.0, Python 3 and the official Sherpa-ONNX 2.0.4 AAR. Adjust the SDK/JDK paths at the top of `build.ps1`. Put the upstream AAR at `deps/sherpa-onnx-2.0.4.aar` and extract its `classes.jar` as `deps/classes.jar`; the script verifies the AAR SHA-256. No model files or signing keys are included in this repository. Run `pwsh -File build.ps1`. A new development key can build a fresh install, but updates to existing installations must be signed with the original key.
