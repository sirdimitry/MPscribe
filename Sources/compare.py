"""Local alignment of one alternative with the editable cue boundaries."""
import json
import re
import subprocess
import sys
import tempfile
from bisect import bisect_right
from difflib import SequenceMatcher
from pathlib import Path

from transcribe import ffmpeg, recognize, progress


def normalized(text):
    return re.findall(r"\w+", text.lower().replace("ё", "е"))


def read_premiere(path):
    raw = path.read_text(encoding="utf-8-sig")
    stamp = r"\d{2}:\d{2}:\d{2}[:;]\d{2}"
    blocks = re.split(rf"(?m)^[ \t]*{stamp}\s*[-–]\s*{stamp}[ \t]*$", raw)
    if len(blocks) < 2:
        raise ValueError("Нужен экспорт Premiere TXT с таймкодами и строками спикеров.")
    words = []
    for block in blocks[1:]:
        lines = [line.strip() for line in block.splitlines() if line.strip()]
        if len(lines) < 2:
            raise ValueError("Проверьте строки спикеров в экспорте Premiere.")
        words.extend(" ".join(lines[1:]).split())
    return words


def align_text(cues, words):
    # Use lexical anchors because Premiere's frame rate is absent from TXT.
    source = []
    boundaries = [0]
    for cue in cues:
        source.extend(normalized(cue["text"]))
        boundaries.append(len(source))
    target = ["".join(normalized(word)) for word in words]
    if not source or not target:
        raise ValueError("Пустая расшифровка")
    matches = SequenceMatcher(None, source, target, autojunk=False)
    if matches.ratio() < 0.18:
        raise ValueError("Недостаточно совпадений. Проверьте, что это та же запись.")
    cuts = [0] * (len(source) + 1)
    for _, i, j, a, b in matches.get_opcodes():
        for pos in range(i, j):
            cuts[pos] = a + round((pos-i) * (b-a) / (j-i))
    cuts[0], cuts[-1] = 0, len(words)
    return [" ".join(words[cuts[i]:cuts[j]]) for i, j in zip(boundaries, boundaries[1:])]


def align_audio(cues, words):
    edges = [(left["end"] + right["start"]) / 2 for left, right in zip(cues, cues[1:])]
    rows = [[] for _ in cues]
    for start, end, text in words:
        rows[bisect_right(edges, (start+end)*500)].append(text.strip())
    if not any(rows):
        raise ValueError("Модель не обнаружила речь")
    return [" ".join(row) for row in rows]


def compare(source, engine, draft, index):
    cues = json.loads(draft.read_text())["cues"]
    if engine == "adobe":
        import adobe
        return align_text(cues, adobe.transcribe(source, ffmpeg))
    if engine == "premiere":
        return align_text(cues, read_premiere(source))
    args = [ffmpeg, "-nostdin", "-v", "error", "-i", source]
    if index >= 0:
        cue = cues[index]
        args.extend(["-ss", str(cue["start"]/1000), "-t", str((cue["end"]-cue["start"])/1000)])
    with tempfile.TemporaryDirectory() as folder:
        wav = Path(folder) / "segment.wav"
        subprocess.run(args + ["-map", "0:a:0", "-ar", "16000", "-ac", "1", "-c:a", "pcm_s16le", wav],
                       check=True, stderr=subprocess.DEVNULL)
        words = recognize(wav, engine)
    if index >= 0:
        return [" ".join(t.strip() for _, _, t in words)]
    progress("Сопоставление реплик")
    return align_audio(cues, words)


if __name__ == "__main__":
    try:
        lines = compare(Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3]), int(sys.argv[4]))
        print(json.dumps(lines, ensure_ascii=False))
    except Exception as error:
        sys.exit(str(error))
