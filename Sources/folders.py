"""List public folders without opening the media payloads."""
import json
import re
from pathlib import PurePosixPath
from urllib.parse import quote, unquote, urlencode, urlsplit
from xml.etree import ElementTree

MEDIA = set("mp3 wav ogg oga opus flac aac m4a m4b aiff aif wma amr caf ac3 webm mkv mp4 mov m4v avi mpg mpeg mxf mts m2ts ts wmv flv 3gp hevc".split())


class Folder(Exception):
    def __init__(self, rows):
        self.rows = rows


def entry(rows, url, name, size=None, mime="", directory=False):
    if directory or mime.startswith(("audio/", "video/")) or PurePosixPath(name).suffix.lower()[1:] in MEDIA:
        rows.append(dict(link=url, name=name, directory=directory, listed=True,
                         variants=[] if directory else [dict(title="Оригинал",size=int(size) if size else None)]))


def disk(session, api, params, data):
    rows = []
    limit = 100
    offset = 0
    while True:
        listing = data["_embedded"]
        for item in listing["items"]:
            address = params["public_key"] + "#mps=" + quote(item["path"], safe="")
            entry(rows, address, item["name"], item.get("size"), item.get("mime_type",""), item["type"]=="dir")
        count = len(listing["items"])
        offset += count
        if not count or offset >= listing["total"]:
            break
        response = session.get(api, params={**params,"limit":limit,"offset":offset},timeout=15)
        response.raise_for_status()
        data = response.json()
    raise Folder(rows)


def google(html):
    match = re.search(r"""(?:window\.)?(?:\['_DRIVE_ivd'\]|_DRIVE_ivd)\s*=\s*'([^']*)'""",html)
    if not match:
        raise ValueError("Google folder unavailable")
    encoded = re.sub(r"\\x([0-9a-fA-F]{2})",lambda m: chr(int(m[1],16)),match[1])
    items = json.loads(encoded.replace("\\'", "'"))[0] or []
    rows = []
    for item in items:
        key, name, mime = item[0],item[2],item[3]
        if not re.fullmatch(r"[\w-]+",key):
            continue
        directory = mime == "application/vnd.google-apps.folder"
        url = "https://drive.google.com/" + ("drive/folders/" if directory else "file/d/") + key
        entry(rows,url,name,mime=mime,directory=directory)
    raise Folder(rows)


def mail(session, api, key):
    rows = []
    offset = 0
    while True:
        response = session.get(api+"folder",params={"weblink":key,"offset":offset,"limit":100}, timeout=15)
        response.raise_for_status()
        body = response.json()["body"]
        items = body["list"]
        previous = len(rows)
        for item in items:
            child = item.get("weblink") or key.rstrip("/") + "/" + item["name"]
            entry(rows,"https://cloud.mail.ru/public/"+quote(child),item["name"],item.get("size"),
                  directory=item.get("type")=="folder")
        offset += len(items)
        total = body.get("count",{})
        if not items or offset >= total.get("folders",0)+total.get("files",0):
            break
        if len(rows)>previous and previous and rows[previous]["link"]==rows[0]["link"]:
            raise ValueError("Repeated page")
    raise Folder(rows)


def nextcloud(session, url):
    parts = urlsplit(url)
    prefix, token = parts.path.rstrip("/").rsplit("/s/",1)
    prefix = prefix.removesuffix("/index.php")
    path = unquote(parts.fragment[4:]) if parts.fragment.startswith("mps=") else "/"
    if ".." in PurePosixPath(path).parts:
        raise ValueError("Invalid path")
    base = parts._replace(fragment="",query="").geturl()
    dav = parts._replace(path=prefix+"/public.php/webdav"+quote(path),fragment="",query="").geturl()
    result = session.request("PROPFIND",dav,auth=(token,""),headers={"Depth":"1"},timeout=15,
                             allow_redirects=False)
    if result.status_code != 207:
        return
    root = ElementTree.fromstring(result.content)
    items = root.findall("{DAV:}response")
    if not items or items[0].find(".//{DAV:}collection") is None:
        return
    rows = []
    for child in items[1:]:
        name = unquote(urlsplit(child.findtext("{DAV:}href")).path.rstrip("/").split("/")[-1])
        directory = child.find(".//{DAV:}collection") is not None
        if directory:
            link = base + "#mps=" + quote(path.rstrip("/")+"/"+name+"/",safe="")
        else:
            link = base + "/download?" + urlencode({"path":path,"files":name})
        entry(rows,link,name,child.findtext(".//{DAV:}getcontentlength"),
              child.findtext(".//{DAV:}getcontenttype") or "",directory)
    raise Folder(rows)
