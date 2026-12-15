import os
import sys
import tempfile
import subprocess
from pathlib import Path

os.environ["HF_HUB_OFFLINE"] = "1"
ffmpeg = Path(__file__).resolve().parents[1] / "MacOS" / "ffmpeg"
os.environ["PATH"] = str(ffmpeg.parent) + os.pathsep + os.defpath
import soundfile as sf


def recognize(wav, model):
    root = Path("models") / model
    if not root.is_dir():
        raise FileNotFoundError("Нет локальной модели " + model)
    if model == "parakeet":
        from parakeet_mlx import from_pretrained
        result = from_pretrained(str(root)).transcribe(wav, chunk_duration=90, overlap_duration=15)
        return [s.text for s in result.sentences]
    if model == "whisper":
        import mlx_whisper
        samples, _ = sf.read(wav, dtype="float32")
        result = mlx_whisper.transcribe(samples, path_or_hf_repo=str(root), language="ru", temperature=0.0)
        return [s["text"] for s in result["segments"]]

    import sherpa_onnx
    rec = sherpa_onnx.OfflineRecognizer.from_transducer(
        encoder=str(root / "encoder.int8.onnx"), decoder=str(root / "decoder.onnx"),
        joiner=str(root / "joiner.onnx"), tokens=str(root / "tokens.txt"),
        model_type="nemo_transducer", num_threads=4)
    parts = []
    with sf.SoundFile(wav) as audio:
        for chunk in audio.blocks(blocksize=25*16000, dtype="float32"):
            stream = rec.create_stream()
            stream.accept_waveform(16000, chunk)
            rec.decode_stream(stream)
            parts.append(stream.result.text)
    return parts


def export(source, folder, model):
    with tempfile.TemporaryDirectory() as temp:
        wav = Path(temp) / "audio.wav"
        subprocess.run([ffmpeg, "-nostdin", "-v", "error", "-i", source,
                        "-map", "0:a:0", "-ar", "16000", "-ac", "1", "-c:a", "pcm_s16le", wav], check=True)
        parts = recognize(wav, model)
    paragraphs = []
    current = []
    for part in parts:
        current.extend(part.split())
        if len(current) >= 55:
            paragraphs.append(" ".join(current))
            current = []
    if current:
        paragraphs.append(" ".join(current))
    if not paragraphs:
        raise ValueError("Речь не обнаружена")
    with tempfile.TemporaryDirectory(dir=folder) as temp:
        ready = Path(temp) / "output.txt"
        ready.write_text("\n\n".join(paragraphs)+"\n", encoding="utf-8")
        index = 1
        while True:
            suffix = "" if index == 1 else f" ({index})"
            target = folder / (source.stem + suffix + ".txt")
            try:
                os.link(ready, target)
                return target
            except FileExistsError:
                index += 1


if __name__ == "__main__":
    try:
        print(export(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]))
    except Exception as error:
        sys.exit(str(error))
