#!/usr/bin/env python3
"""АлХиТех Приложения — каталог магазина на сервере.

Собирает /opt/matrix/dl/store/store.json и складывает рядом APK.
Телефоны читают каталог по адресу
  https://chatcoop.a-vago.ru/dl/vw33759ty1ulx9y1gc4p/store/store.json

Команды:
  python3 /opt/matrix/store/store.py sync            — забрать новые сборки (запускает таймер раз в 5 минут)
  python3 /opt/matrix/store/store.py status          — что сейчас в каталоге
  python3 /opt/matrix/store/store.py notes chat "Пункт 1" "Пункт 2"
                                                     — «Что нового» для последней тестовой сборки
  python3 /opt/matrix/store/store.py release chat    — тестовую сборку выдать всем (в «Стабильный»)

Откуда берутся сборки:
  chat  — /opt/matrix/dl/coopchat.apk + android-version.json (их уже кладёт auto-update-android.sh)
  store — релиз store-latest в GitHub PowerUSSR/alchetech-store

Настройки программ — /opt/matrix/store/apps.json. Если у программы "autoStable": true,
новая сборка сразу уходит всем; если false — сначала только в канал «Тестовый»,
а всем — после команды release.
"""

import hashlib
import json
import os
import shutil
import sys
import tempfile
import time
import urllib.request

BASE = os.environ.get("STORE_BASE", "/opt/matrix/store")
DL = os.environ.get("STORE_DL", "/opt/matrix/dl")
PUBLIC = "https://chatcoop.a-vago.ru/dl/vw33759ty1ulx9y1gc4p"
STORE_RELEASE = os.environ.get(
    "STORE_RELEASE",
    "https://github.com/PowerUSSR/alchetech-store/releases/download/store-latest",
)
KEEP = 3  # сколько последних APK каждой программы хранить

OUT_DIR = os.path.join(DL, "store")
APK_DIR = os.path.join(OUT_DIR, "apk")
STATE = os.path.join(BASE, "state.json")
APPS = os.path.join(BASE, "apps.json")

DEFAULT_APPS = {
    "apps": [
        {
            "id": "chat",
            "package": "ru.alchetech.chat",
            "name": "АлХиТех Чат",
            "summary": "Рабочий мессенджер",
            "description": "Переписка, звонки и файлы внутри компании",
            "source": "coopchat",
            "autoStable": True,
        },
        {
            "id": "warehouse",
            "package": "ru.alchetech.warehouse",
            "name": "Склад АлХиТех",
            "summary": "Учёт оборудования",
            "comingSoon": True,
        },
        {
            "id": "store",
            "package": "ru.alchetech.store",
            "name": "АлХиТех Приложения",
            "summary": "Магазин программ компании",
            "source": "github-store",
            "autoStable": True,
        },
    ]
}

DEFAULT_NOTES = ["Исправления и улучшения"]


def now():
    return time.strftime("%Y-%m-%d %H:%M:%S")


def log(*a):
    print(now(), *a, flush=True)


def load_json(path, default):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        return default


def save_json(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".tmp-")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
    os.chmod(tmp, 0o644)
    os.replace(tmp, path)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def http_get(url, timeout=60):
    req = urllib.request.Request(url, headers={"User-Agent": "alchetech-store-sync"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def http_download(url, dest):
    req = urllib.request.Request(url, headers={"User-Agent": "alchetech-store-sync"})
    tmp = dest + ".part"
    with urllib.request.urlopen(req, timeout=300) as r, open(tmp, "wb") as f:
        shutil.copyfileobj(r, f, 1 << 20)
    os.replace(tmp, dest)


# ---------------- новые сборки ----------------

def add_build(state, app_id, build, src_path, version, auto_stable, notes=None):
    """Положить APK в каталог как новую тестовую (и, если надо, стабильную) сборку."""
    os.makedirs(APK_DIR, exist_ok=True)
    name = "%s-%d.apk" % (app_id, build)
    dest = os.path.join(APK_DIR, name)
    if os.path.abspath(src_path) != os.path.abspath(dest):
        shutil.copyfile(src_path, dest + ".part")
        os.replace(dest + ".part", dest)
    os.chmod(dest, 0o644)
    rel = {
        "build": build,
        "version": version,
        "url": "%s/store/apk/%s" % (PUBLIC, name),
        "sha256": sha256(dest),
        "size": os.path.getsize(dest),
        "date": time.strftime("%d.%m.%Y"),
        "notes": notes or list(DEFAULT_NOTES),
    }
    st = state.setdefault(app_id, {})
    st["test"] = rel
    if auto_stable or "stable" not in st:
        promote(state, app_id)
    log("новая сборка %s %d (%s)" % (app_id, build, "всем" if auto_stable else "тестовый канал"))
    return True


def promote(state, app_id):
    st = state.get(app_id, {})
    test = st.get("test")
    if not test:
        return False
    old = st.get("stable")
    if old and old.get("build") != test.get("build"):
        hist = st.setdefault("history", [])
        hist.insert(0, {"build": old["build"], "date": old.get("date", ""),
                        "notes": "; ".join(old.get("notes", []))[:120]})
        del hist[5:]
    st["stable"] = dict(test)
    return True


def sync_coopchat(state, app):
    vf = os.path.join(DL, "android-version.json")
    apk = os.path.join(DL, "coopchat.apk")
    if not (os.path.exists(vf) and os.path.exists(apk)):
        log("chat: нет %s или %s — пропускаю" % (vf, apk))
        return False
    build = int(load_json(vf, {}).get("build", 0))
    have = state.get(app["id"], {}).get("test", {}).get("build", 0)
    if build <= have:
        return False
    # Файл APK меняется тем же скриптом — проверяем, что он уже дописан.
    if time.time() - os.path.getmtime(apk) < 20:
        log("chat: coopchat.apk только что изменился, заберу в следующий раз")
        return False
    return add_build(state, app["id"], build, apk, "", app.get("autoStable", True))


def sync_github_store(state, app):
    try:
        info = json.loads(http_get(STORE_RELEASE + "/store-version.json"))
    except Exception as e:
        log("store: не удалось прочитать store-version.json:", e)
        return False
    build = int(info.get("build", 0))
    have = state.get(app["id"], {}).get("test", {}).get("build", 0)
    if build <= have:
        return False
    os.makedirs(APK_DIR, exist_ok=True)
    dest = os.path.join(APK_DIR, "%s-%d.apk" % (app["id"], build))
    http_download(STORE_RELEASE + "/alchetech-store.apk", dest)
    want = str(info.get("sha256", "")).lower()
    if want and sha256(dest) != want:
        os.remove(dest)
        log("store: скачанный APK не совпал по контрольной сумме — пропускаю")
        return False
    # Отдельная постоянная ссылка для первой установки магазина.
    shutil.copyfile(dest, os.path.join(DL, "alchetech-store.apk.part"))
    os.replace(os.path.join(DL, "alchetech-store.apk.part"), os.path.join(DL, "alchetech-store.apk"))
    os.chmod(os.path.join(DL, "alchetech-store.apk"), 0o644)
    return add_build(state, app["id"], build, dest, str(info.get("version", "")),
                     app.get("autoStable", True))


SOURCES = {"coopchat": sync_coopchat, "github-store": sync_github_store}


def cleanup(state):
    """Оставить последние KEEP файлов каждой программы (и всё, на что ссылается каталог)."""
    if not os.path.isdir(APK_DIR):
        return
    used = set()
    for st in state.values():
        for ch in ("stable", "test"):
            if st.get(ch):
                used.add(os.path.basename(st[ch]["url"]))
    by_app = {}
    for f in os.listdir(APK_DIR):
        if f.endswith(".apk") and "-" in f:
            app_id, _, rest = f.rpartition("-")
            try:
                by_app.setdefault(app_id, []).append((int(rest[:-4]), f))
            except ValueError:
                pass
    for app_id, files in by_app.items():
        files.sort(reverse=True)
        for _, f in files[KEEP:]:
            if f not in used:
                os.remove(os.path.join(APK_DIR, f))
                log("удалён старый файл", f)


def write_catalog(apps_cfg, state):
    out = {"generated": now(), "apps": []}
    for app in apps_cfg["apps"]:
        item = {k: app[k] for k in ("id", "package", "name", "summary", "description")
                if k in app}
        if app.get("comingSoon"):
            item["comingSoon"] = True
        st = state.get(app["id"], {})
        chans = {ch: st[ch] for ch in ("stable", "test") if st.get(ch)}
        if chans:
            item["channels"] = chans
        if st.get("history"):
            item["history"] = st["history"]
        if chans or app.get("comingSoon"):
            out["apps"].append(item)
    save_json(os.path.join(OUT_DIR, "store.json"), out)


def load_apps():
    if not os.path.exists(APPS):
        save_json(APPS, DEFAULT_APPS)
    return load_json(APPS, DEFAULT_APPS)


def fix_dirs():
    """Папки каталога должны быть открыты для nginx (rwxr-xr-x).
    Другие скрипты в /opt/matrix/dl могут менять права — возвращаем их."""
    for d in (OUT_DIR, APK_DIR):
        os.makedirs(d, exist_ok=True)
        if os.stat(d).st_mode & 0o777 != 0o755:
            os.chmod(d, 0o755)
            log("права папки исправлены:", d)


def cmd_sync():
    fix_dirs()
    apps_cfg = load_apps()
    state = load_json(STATE, {})
    changed = False
    for app in apps_cfg["apps"]:
        fn = SOURCES.get(app.get("source", ""))
        if fn:
            try:
                changed = fn(state, app) or changed
            except Exception as e:
                log("%s: ошибка: %s" % (app["id"], e))
    if changed:
        save_json(STATE, state)
        cleanup(state)
    if changed or not os.path.exists(os.path.join(OUT_DIR, "store.json")):
        write_catalog(apps_cfg, state)
        log("каталог обновлён")


def cmd_status():
    apps_cfg = load_apps()
    state = load_json(STATE, {})
    print("%-10s %-22s %-24s %-24s" % ("программа", "название", "стабильный (всем)", "тестовый"))
    for app in apps_cfg["apps"]:
        st = state.get(app["id"], {})

        def fmt(ch):
            r = st.get(ch)
            return "%s · %s" % (r["build"], r.get("date", "")) if r else "—"
        name = app.get("name", "")[:22]
        if app.get("comingSoon"):
            print("%-10s %-22s %s" % (app["id"], name, "скоро"))
        else:
            print("%-10s %-22s %-24s %-24s" % (app["id"], name, fmt("stable"), fmt("test")))
    print()
    print("Каталог:", "%s/store/store.json" % PUBLIC)


def cmd_notes(app_id, notes):
    apps_cfg = load_apps()
    state = load_json(STATE, {})
    st = state.get(app_id)
    if not st or not st.get("test"):
        sys.exit("Нет сборок для «%s». Посмотрите: store.py status" % app_id)
    st["test"]["notes"] = notes
    if st.get("stable", {}).get("build") == st["test"]["build"]:
        st["stable"]["notes"] = notes
    save_json(STATE, state)
    write_catalog(apps_cfg, state)
    print("«Что нового» для %s сборки %s записано." % (app_id, st["test"]["build"]))


def cmd_release(app_id):
    apps_cfg = load_apps()
    state = load_json(STATE, {})
    if not promote(state, app_id):
        sys.exit("Нет тестовой сборки для «%s»" % app_id)
    save_json(STATE, state)
    cleanup(state)
    write_catalog(apps_cfg, state)
    print("Сборка %s программы %s выдана всем." % (state[app_id]["stable"]["build"], app_id))


def main():
    a = sys.argv[1:]
    if not a or a[0] == "sync":
        cmd_sync()
    elif a[0] == "status":
        cmd_status()
    elif a[0] == "notes" and len(a) >= 3:
        cmd_notes(a[1], a[2:])
    elif a[0] == "release" and len(a) == 2:
        cmd_release(a[1])
    else:
        print(__doc__)
        sys.exit(1)


if __name__ == "__main__":
    main()
