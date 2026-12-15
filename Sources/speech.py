import re
from collections import Counter
import soundfile as sf


def diarize(wav):
    import sherpa_onnx as s
    config = s.OfflineSpeakerDiarizationConfig(
        segmentation=s.OfflineSpeakerSegmentationModelConfig(
            pyannote=s.OfflineSpeakerSegmentationPyannoteModelConfig(model="models/voices/segment.onnx"),
            num_threads=4),
        embedding=s.SpeakerEmbeddingExtractorConfig(model="models/voices/embed.onnx", num_threads=4),
        clustering=s.FastClusteringConfig(num_clusters=-1, threshold=0.75))
    engine = s.OfflineSpeakerDiarization(config)
    audio, rate = sf.read(wav, dtype="float32")
    assert rate == engine.sample_rate
    return engine.process(audio).sort_by_start_time()


def assign_names(cues, stem):
    totals = Counter()
    texts = {}
    for cue in cues:
        speaker = cue["speaker"]
        totals[speaker] += cue["end"] - cue["start"]
        texts.setdefault(speaker, []).append(cue["text"])
    if not totals or "" in totals:
        return {}
    main, duration = totals.most_common(1)[0]
    names = {}
    pattern = r"([А-ЯЁ][а-яё]{1,24} [А-ЯЁ][а-яё]{1,24})"
    for speaker, parts in texts.items():
        text = " ".join(parts)
        candidates = set(re.findall(r"(?i:меня зовут|представлюсь)[, ]+" + pattern + r"(?=[.,!?]|$)", text))
        if speaker == main and duration > sum(totals.values()) * 0.75 and re.fullmatch(pattern, stem) and not re.search(r"^(Интервью|Запись|Встреча|Разговор|Эфир|Доклад|Выступление) ", stem):
            if re.search(r"(?:ов|ев|ин|ова|ева|ина|ский|ская|енко)$", stem):
                candidates.add(stem)
        if len(candidates) == 1:
            names[speaker] = candidates.pop()
        elif not candidates and re.search(r"\bя (?:специальный )?корреспондент\b", text, re.I):
            names[speaker] = "Корреспондент"
    return names


def make_cues(words, turns, duration):
    cues = []
    labels = {}
    index = 0
    for start, end, text in words:
        text = text.strip()
        if not text:
            continue
        speaker = ""
        if turns:
            midpoint = (start + end) / 2
            while index + 1 < len(turns) and midpoint >= (turns[index].end + turns[index+1].start) / 2:
                index += 1
            speaker = labels.setdefault(turns[index].speaker, str(len(labels)+1))
        start = max(0, min(round(duration*1000)-1, round(start*1000)))
        end = max(start+1, min(round(duration*1000), round(end*1000)))
        last = cues[-1] if cues else None
        if last and last["speaker"] == speaker and (start <= last["start"] or (
            start - last["end"] < 650 and end - last["start"] <= 6500
            and len(last["text"]) + len(text) < 82 and not last["text"].endswith((".", "!", "?", "…")))):
            last["text"] += " " + text
            last["end"] = max(last["end"], end)
        elif last and start <= last["start"]:
            last["text"] += " " + text
        else:
            if last:
                last["end"] = min(last["end"], start)
            cues.append(dict(start=start, end=end, text=text, speaker=speaker, timings=[]))
        cues[-1]["timings"].append(dict(start=start, end=end))
    for cue in cues:
        cue["original"] = cue["text"]
    if not cues:
        raise ValueError("Речь не обнаружена")
    return cues


def paragraphs(cues, names):
    blocks = []
    previous = None
    for cue in cues:
        speaker = cue["speaker"]
        if previous != speaker or len(blocks[-1]) >= 380:
            label = names.get(speaker, "Спикер " + speaker) + ": " if speaker else ""
            blocks.append(label + cue["text"])
        else:
            blocks[-1] += " " + cue["text"]
        previous = speaker
    return "\n\n".join(blocks) + "\n"
