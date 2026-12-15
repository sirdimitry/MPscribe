"""Resolve public files and folders and cache short-lived stream choices locally."""
import concurrent.futures
import hashlib
import json
import tempfile
import re
import subprocess
import sys
import time
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import parse_qs, quote, unquote, urljoin, urlsplit

import requests
import folders


class LinkError(Exception):
    pass


class Form(HTMLParser):
    def __init__(self):
        super().__init__()
        self.action = None
        self.fields = {}

    def handle_starttag(self, tag, attrs):
        values = dict(attrs)
        if tag == "form" and values.get("id") == "download-form":
            self.action = values.get("action")
        if tag == "input" and values.get("name"):
            self.fields[values["name"]] = values.get("value", "")


def file_name(name):
    name = re.sub(r'[/\\:\x00-\x1f]', "_", name).strip(" .")
    return name[:110] or "Media"


def original(name, size, url):
    return file_name(name), {"Оригинал": (int(size) if size else None, url)}


def page(session, url):
    with session.get(url, timeout=15, stream=True) as response:
        response.raise_for_status()
        return response.raw.read(3000000, decode_content=True).decode("utf-8", "replace")


def audio_track(session, master):
    try:
        playlist = page(session, master)
        for line in playlist.splitlines():
            if line.startswith("#EXT-X-MEDIA:") and "TYPE=AUDIO" in line:
                found = re.search(r'URI="([^"]+)"', line)
                if found:
                    address = urljoin(master, found[1])
                    if urlsplit(address).hostname == "streaming.disk.yandex.net" and address.startswith("https://"):
                        return address
    except requests.RequestException:
        pass
    return None


def yandex(session, url, selected):
    api = "https://cloud-api.yandex.net/v1/disk/public/resources"
    parts = urlsplit(url)
    root = parts._replace(fragment="").geturl()
    params = {"public_key":root}
    if parts.fragment.startswith("mps="):
        params["path"] = unquote(parts.fragment[4:])
        url = root.split("?")[0].rstrip("/") + "/" + quote(params["path"].lstrip("/"))
    response = session.get(api, params={**params,"limit":100}, timeout=15)
    response.raise_for_status()
    data = response.json()
    if data["type"] != "file":
        folders.disk(session, api, params, data)
    download = data.get("file")
    if not download:
        response = session.get(api + "/download", params=params, timeout=15)
        response.raise_for_status()
        download = response.json()["href"]
    name, options = original(data["name"], data.get("size"), download)
    if data.get("media_type") != "video" or selected == "Оригинал":
        return name, options
    for _ in range(3):
        try:
            with requests.Session() as web:
                web.headers["User-Agent"] = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 Version/18.0 Safari/605.1.15"
                html = page(web, url)
            marker = '"videoStreams":'
            if marker not in html:
                continue
            streams = json.JSONDecoder().raw_decode(html.split(marker, 1)[1].lstrip())[0]
            choices = []
            audio = None
            for stream in streams["videos"]:
                address = stream["url"]
                if urlsplit(address).hostname != "streaming.disk.yandex.net" or not address.startswith("https://"):
                    continue
                if stream.get("dimension") == "adaptive":
                    audio = audio_track(session, address)
                height = (stream.get("size") or {}).get("height")
                if height:
                    choices.append((int(height), address))
            if choices:
                height, address = min(choices)
                options = {f"Видео {height}p": (None, address), **options}
            if audio:
                options = {"Только звук": (None, audio), **options}
            if choices or audio:
                return name, options
        except (requests.RequestException, KeyError, ValueError, TypeError):
            break
    return name, options


def inspect_download(session, url, fallback, google=False):
    for attempt in range(2):
        with session.get(url, headers={"Range":"bytes=0-0"}, stream=True, timeout=18) as response:
            response.raise_for_status()
            content_type = response.headers.get("Content-Type","").lower()
            if "application/zip" in content_type or "application/x-zip" in content_type:
                raise LinkError("Сервис вернул архив. Выберите отдельную запись.")
            if "text/html" not in content_type:
                from email.message import Message
                message = Message()
                message["Content-Disposition"] = response.headers.get("Content-Disposition","")
                size = response.headers.get("Content-Range","").split("/")[-1]
                if not size.isdecimal():
                    size = response.headers.get("Content-Length") if response.status_code == 200 else None
                return original(message.get_filename() or fallback, size, url)
            form = Form()
            form.feed(response.raw.read(500000, decode_content=True).decode("utf-8","replace"))
            if not google or not form.action or urlsplit(form.action).hostname != "drive.usercontent.google.com":
                break
            url = requests.Request("GET", form.action, params=form.fields).prepare().url
    raise LinkError("Нужна публичная ссылка на файл без пароля и входа")


def resolve(session, url, selected=None):
    parts = urlsplit(url)
    host = parts.hostname or ""
    if parts.scheme != "https" or not host or parts.username or parts.password:
        raise LinkError("Укажите публичную HTTPS-ссылку")
    if host in {"yadi.sk", "disk.yandex.ru", "disk.yandex.com", "disk.360.yandex.ru"}:
        return yandex(session, url, selected)
    if host in {"drive.google.com", "drive.usercontent.google.com"}:
        if "/folders/" in parts.path:
            folders.google(page(session, url))
        match = re.search(r"/file/d/([\w-]+)", parts.path)
        query = parse_qs(parts.query)
        key = match[1] if match else query.get("id", [""])[0]
        if not re.fullmatch(r"[\w-]+", key):
            raise LinkError("Выберите файл Google Drive")
        address = "https://drive.usercontent.google.com/download?export=download&id=" + key
        if "resourcekey" in query:
            address += "&resourcekey=" + quote(query["resourcekey"][0], safe="")
        return inspect_download(session, address, "Google Drive " + key[:8], True)
    if host == "cloud.mail.ru" and parts.path.startswith("/public/"):
        key = unquote(parts.path[8:]).strip("/")
        api = "https://cloud.mail.ru/api/v2/"
        response = session.get(api+"file", params={"weblink":key}, timeout=15)
        data = response.json().get("body") if response.ok else None
        if not data or data.get("type") == "folder":
            folders.mail(session, api, key)
        dispatcher = session.get(api+"dispatcher", timeout=15).json()["body"]
        base = dispatcher["weblink_get"][0]["url"]
        if not base.startswith("https://") or not urlsplit(base).hostname.endswith(".mail.ru"):
            raise LinkError("Сервис не выдал ссылку на файл")
        return original(data["name"], data.get("size"), base.rstrip("/") + "/" + quote(key))
    match = re.fullmatch(r"(.*/s/[\w-]+)(?:/download)?/?", parts.path)
    if match:
        if not parts.path.endswith("/download") and not selected:
            folders.nextcloud(session, url)
        address = parts._replace(path=match[1]+"/download", fragment="").geturl()
        return inspect_download(session, address, "Nextcloud")
    raise LinkError("Поддерживаются Яндекс Диск, Google Drive, Облако Mail и Nextcloud")


def stream_cache(url):
    folder = Path.home() / "Library/Caches/MPScribe/streams"
    folder.mkdir(mode=0o700, parents=True, exist_ok=True)
    return folder / hashlib.sha256(url.encode()).hexdigest()


def remember(url, name, options):
    streams = {key: value for key, value in options.items() if key != "Оригинал"}
    if not streams:
        return
    path = stream_cache(url)
    with tempfile.NamedTemporaryFile("w", dir=path.parent, delete=False) as temp:
        json.dump([name, streams], temp)
    Path(temp.name).replace(path)


def selected_source(session, info):
    title = info["title"]
    if title != "Оригинал":
        path = stream_cache(info["link"])
        try:
            if time.time()-path.stat().st_mtime < 300:
                name, streams = json.loads(path.read_text())
                if title in streams:
                    address = urlsplit(streams[title][1])
                    if address.scheme == "https" and address.hostname == "streaming.disk.yandex.net":
                        return name, streams
        except (OSError, ValueError, KeyError, TypeError):
            pass
    return resolve(session, info["link"], title)


def preview(url):
    try:
        with requests.Session() as session:
            name, options = resolve(session, url)
            remember(url, name, options)
            return dict(link=url, name=name, variants=[dict(title=k, size=v[0]) for k,v in options.items()])
    except folders.Folder as folder:
        if folder.rows:
            return folder.rows
        issue = "В папке нет доступных аудио и видео"
    except LinkError as error:
        issue = str(error)
    except requests.HTTPError as error:
        issue = f"HTTP {error.response.status_code} · проверьте доступ"
    except Exception:
        issue = "Не удалось получить сведения о файле"
    return dict(link=url, name=url.split("/")[2][:100] if url.count("/") >= 2 else "Ссылка", variants=[], issue=issue)


def download_audio(ffmpeg, url, partial, title, progress):
    import re
    # Keep FFmpeg diagnostics (including signed URLs) inside this process.
    command = [ffmpeg, "-nostdin", "-hide_banner", "-nostats", "-progress", "pipe:2",
               "-y", "-rw_timeout", "30000000", "-protocol_whitelist", "https,tls,tcp,crypto",
               "-i", url, "-map", "0:a:0", "-ar", "16000", "-ac", "1", "-f", "wav", partial]
    duration = elapsed = 0.0
    with subprocess.Popen(command, stderr=subprocess.PIPE, text=True, errors="replace") as worker:
        for line in worker.stderr:
            match = re.match(r"^  Duration: ([0-9]+):([0-9]+):([0-9.]+),", line)
            if match:
                h, m, sec = map(float, match.groups())
                duration = h*3600 + m*60 + sec
            if line.startswith("out_time_us=") and line[12:].strip().isdigit():
                elapsed = max(elapsed, int(line[12:]) / 1e6)
                if duration:
                    progress("Загрузка · " + title, min(0.99, elapsed / duration))
                else:
                    progress(f"Загрузка · {int(elapsed)//60}:{int(elapsed)%60:02d}")
        if worker.wait():
            raise LinkError("Ошибка загрузки звуковой дорожки")
    progress("Загрузка · " + title, 1)


def fetch(info, target, progress, ffmpeg):
    if target.is_file():
        return
    target.parent.mkdir(parents=True, exist_ok=True)
    partial = target.parent / ".loading"
    progress("Проверка ссылки")
    try:
        with requests.Session() as session:
            title = info["title"]
            name, options = selected_source(session, info)
            if title not in options or name != info["name"]:
                raise LinkError("Источник изменился. Добавьте ссылку заново.")
            size, url = options[title]
            if info.get("size") is not None and size != info["size"]:
                raise LinkError("Размер изменился. Подтвердите загрузку заново.")
            progress("Загрузка · " + title)
            if title.startswith("Видео ") or title == "Только звук":
                download_audio(ffmpeg, url, partial, title, progress)
            else:
                with session.get(url, stream=True, timeout=30, headers={"Accept-Encoding":"identity"}) as response:
                    response.raise_for_status()
                    if "text/html" in response.headers.get("Content-Type","").lower():
                        raise LinkError("Ссылка требует входа или подтверждения доступа")
                    length = int(response.headers.get("Content-Length") or 0)
                    if size and length and size != length:
                        raise LinkError("Размер файла изменился. Проверьте ссылку заново.")
                    total = size or length
                    with partial.open("wb") as stream:
                        last = 0
                        for chunk in response.iter_content(256*1024):
                            if size and stream.tell()+len(chunk)>size:
                                raise LinkError("Источник превысил подтверждённый размер")
                            stream.write(chunk)
                            if time.monotonic()-last > .2:
                                if total:
                                    progress("Загрузка", min(stream.tell()/total, 1))
                                else:
                                    progress(f"Загрузка · {stream.tell()/1048576:.1f} МБ")
                                last = time.monotonic()
                    if total and partial.stat().st_size != total:
                        raise LinkError("Файл загружен не полностью")
            if partial.stat().st_size < 1:
                raise LinkError("Пустой файл")
            partial.replace(target)
    except LinkError:
        raise
    except Exception:
        raise LinkError("Загрузка не удалась. Проверьте ссылку или выберите другой вариант.") from None
    finally:
        partial.unlink(missing_ok=True)


if __name__ == "__main__":
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        rows = {}
        for result in pool.map(preview, json.load(sys.stdin)):
            for row in result if isinstance(result, list) else [result]:
                rows.setdefault(row["link"],row)
        print(json.dumps(list(rows.values())))
