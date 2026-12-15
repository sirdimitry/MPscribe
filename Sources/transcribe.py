import json
import os
from speech import assign_names, diarize, make_cues, paragraphs
import sys
import tempfile
import subprocess
from pathlib import Path

os.environ["HF_HUB_OFFLINE"] = "1"
ffmpeg = Path(__file__).resolve().parents[1] / "MacOS" / "ffmpeg"
os.environ["PATH"] = str(ffmpeg.parent) + os.pathsep + os.defpath
import soundfile as sf


def token_words(tokens, duration):
    words = []
    for start, end, token in tokens:
        token = token.replace("▁", " ")
        if token.startswith(" ") or not words:
            words.append([start, end, token.strip()])
        else:
            words[-1][1] = end
            words[-1][2] += token
    for i, word in enumerate(words):
        if word[1] is None:
            word[1] = min(word[0]+0.55, words[i+1][0] if i+1 < len(words) else duration)
    return words


def recognize(wav, model):
    root = Path("models") / model
    if not root.is_dir():
        raise FileNotFoundError("Нет локальной модели " + model)
    if model == "parakeet":
        from parakeet_mlx import from_pretrained
        result = from_pretrained(str(root)).transcribe(wav, chunk_duration=90, overlap_duration=15)
        return token_words(((t.start, t.end, t.text) for t in result.tokens), sf.info(wav).duration)
    if model == "whisper":
        import mlx_whisper
        samples, _ = sf.read(wav, dtype="float32")
        result = mlx_whisper.transcribe(samples, path_or_hf_repo=str(root), language="ru", temperature=0.0, word_timestamps=True)
        return [(w["start"], w["end"], w["word"]) for s in result["segments"] for w in s["words"]]

    import sherpa_onnx
    if model == "e2e":
        files = ["gigaam_v4_e2e_rnnt_" + tail for tail in
                 ("encoder_int8.onnx", "decoder.onnx", "joint.onnx", "tokens.txt")]
    else:
        files = ["encoder.int8.onnx", "decoder.onnx", "joiner.onnx", "tokens.txt"]
    encoder, decoder, joiner, tokens = [str(root / name) for name in files]
    rec = sherpa_onnx.OfflineRecognizer.from_transducer(
        encoder=encoder, decoder=decoder, joiner=joiner, tokens=tokens,
        model_type="nemo_transducer", feature_dim=64, num_threads=4)
    words = []
    with sf.SoundFile(wav) as audio:
        for index, chunk in enumerate(audio.blocks(blocksize=25*16000, dtype="float32")):
            stream = rec.create_stream()
            stream.accept_waveform(16000, chunk)
            rec.decode_stream(stream)
            result = stream.result
            offset = index*25
            pieces = [(offset+t, None, token) for t, token in zip(result.timestamps, result.tokens)]
            words.extend(token_words(pieces, offset+len(chunk)/16000))
    return words


def export(source, folder, model, job_id, voices):
    with tempfile.TemporaryDirectory() as temp:
        wav = Path(temp) / "audio.wav"
        subprocess.run([ffmpeg, "-nostdin", "-v", "error", "-i", source,
                        "-map", "0:a:0", "-ar", "16000", "-ac", "1", "-c:a", "pcm_s16le", wav], check=True)
        words = recognize(wav, model)
        turns = diarize(wav) if voices else []
        cues = make_cues(words, turns, sf.info(wav).duration)
    names = assign_names(cues, source.stem)
    drafts = Path("drafts")
    drafts.mkdir(exist_ok=True)
    draft = drafts / (job_id + ".json")
    temporary = draft.with_suffix(".tmp")
    temporary.write_text(json.dumps(dict(cues=cues, names=names), ensure_ascii=False))
    temporary.replace(draft)
    with tempfile.TemporaryDirectory(dir=folder) as temp:
        ready = Path(temp) / "output.txt"
        ready.write_text(paragraphs(cues, names), encoding="utf-8")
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
        print(export(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3], sys.argv[4], sys.argv[5] == "1"))
    except Exception as error:
        sys.exit(str(error))
