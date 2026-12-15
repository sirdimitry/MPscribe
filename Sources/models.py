"""Install pinned model files in the application's private model directory."""
import fcntl
import hashlib
import json
import sys
import time
import urllib.request
from pathlib import Path

catalog = json.loads(Path(__file__).with_name("models.json").read_text())


def valid(path, spec):
    if not path.is_file() or path.stat().st_size != spec["size"]:
        return False
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest() == spec["sha256"]


def download(url, target, spec):
    partial = target.with_name(target.name + ".part")
    size = spec["size"]
    for attempt in range(5):
        try:
            offset = partial.stat().st_size if partial.exists() else 0
            if offset >= size:
                if valid(partial, spec):
                    partial.replace(target)
                    return
                partial.unlink()
                offset = 0
            request = urllib.request.Request(url, headers={"Range": f"bytes={offset}-"})
            with urllib.request.urlopen(request, timeout=30) as response:
                if response.status == 200:
                    offset = 0
                elif response.headers.get("Content-Range") != f"bytes {offset}-{size-1}/{size}":
                    raise ValueError("Неверный диапазон загрузки")
                with partial.open("ab" if offset else "wb") as stream:
                    while chunk := response.read(1024 * 1024):
                        stream.write(chunk)
            if not valid(partial, spec):
                raise ValueError("Файл не прошёл проверку SHA-256")
            partial.replace(target)
            return
        except (OSError, ValueError):
            if attempt == 4:
                raise
            time.sleep(2**attempt)


def install(name, check_only):
    model = catalog[name]
    folder = Path("models") / name
    folder.mkdir(parents=True, exist_ok=True)
    with (folder / ".install.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        verify_files(folder, model, check_only)


def verify_files(folder, model, check_only):
    for filename, spec in model["files"].items():
        target = folder / filename
        if valid(target, spec):
            continue
        if check_only:
            sys.exit(2)
        url = spec.get("url") or f"https://huggingface.co/{model['repo']}/resolve/{model['revision']}/{filename}"
        download(url, target, spec)


if __name__ == "__main__":
    install(sys.argv[1], sys.argv[2] == "check")
