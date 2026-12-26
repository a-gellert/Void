#!/usr/bin/env python3
"""
Сборка Void Clash 3D для веба.

  python tools/build.py bridge            Яндекс Игры, CrazyGames, VK (Playgama Bridge) -> dist/web/bridge
  python tools/build.py poki              Poki (Poki SDK)                               -> dist/web/poki
  ... --debug                             отладочная сборка                             -> dist/web/<площадка>_debug
  ... --bench                             релизный движок с командами проверок, для замера FPS -> dist/web/<площадка>_bench
  ... --zip                               ещё и архив для загрузки, index.html в корне

Проект копируется в отдельную папку, и там правятся зависимости и HTML-шаблон: game.project репозитория
не меняется, открытый редактор Defold не мешает, повторная сборка пересобирает только изменившееся.
Defold ищется в DEFOLD_HOME и обычных местах установки.
"""
import glob
import hashlib
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import zipfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DEPS = [
    "https://github.com/Insality/defold-event/archive/refs/tags/21.zip",
    "https://github.com/Insality/druid/archive/refs/tags/1.3.0.zip",
]
TARGETS = {
    "bridge": {
        "template": "/res/web/engine_template.html",
        "dep": "https://github.com/playgama/bridge-defold/archive/refs/tags/v2.5.0.zip",
        "zip": "web_bridge_release.zip",
        "must": ["playgama-bridge.js", "dmloader.js", "canvas-container"],
        "never": ["poki-sdk"],
        "drop": ["poki_template.html", "engine_template.html", ".gitattributes"],
    },
    "poki": {
        "template": "/res/web/poki_template.html",
        "dep": "https://github.com/defold/extension-poki-sdk/archive/3e0c3296e6c4a27b99387d9c54d06626daa94b89.zip",
        "zip": "poki.zip",
        "stub": "bridge/bridge.lua",
        "must": ["poki-sdk.js", "PokiSDK.init()", "dmloader.js", "poki-sdk-setup"],
        "never": ["playgama-bridge.js"],
        "drop": ["poki_template.html", "engine_template.html", "playgama-bridge-config.json", ".gitattributes"],
    },
}
SKIP = {".git", ".internal", "build", "dist", "bundle", "tools", "docs", "void", ".agents"}


def find_defold():
    places = [os.environ.get("DEFOLD_HOME"), "D:/Programs/Defold", "C:/Program Files (x86)/Defold",
              "C:/Program Files/Defold", os.path.join(os.environ.get("LOCALAPPDATA", ""), "Defold")]
    for home in filter(None, places):
        java = glob.glob(os.path.join(home, "packages", "jdk-*", "bin", "java.exe"))
        jar = glob.glob(os.path.join(home, "packages", "defold-*.jar"))
        if java and jar:
            return java[0], jar[0]
    sys.exit("Defold не найден. Укажите папку установки в переменной DEFOLD_HOME.")


def sync(src, dst):
    """Копия проекта: переписываются только изменившиеся файлы, лишние удаляются."""
    seen = set()
    for base, dirs, files in os.walk(src):
        rel = os.path.relpath(base, src)
        if rel == ".":
            dirs[:] = [d for d in dirs if d not in SKIP]
        for name in files:
            path = os.path.normpath(os.path.join(rel, name))
            if rel == "." and name != "game.project":
                continue
            seen.add(path)
            a, b = os.path.join(src, path), os.path.join(dst, path)
            sa = os.stat(a)
            if os.path.exists(b):
                sb = os.stat(b)
                if sb.st_size == sa.st_size and int(sb.st_mtime) == int(sa.st_mtime):
                    continue
            os.makedirs(os.path.dirname(b), exist_ok=True)
            shutil.copy2(a, b)
    for base, dirs, files in os.walk(dst):
        rel = os.path.relpath(base, dst)
        if rel == ".":
            dirs[:] = [d for d in dirs if d not in SKIP]
        for name in files:
            path = os.path.normpath(os.path.join(rel, name))
            if path not in seen and path != "game.project":
                os.remove(os.path.join(dst, path))


def configure(stage, target, bench=False):
    path = os.path.join(stage, "game.project")
    text = open(os.path.join(ROOT, "game.project"), encoding="utf-8").read()
    text = re.sub(r"htmlfile\s*=[^\r\n]*", "htmlfile = " + target["template"], text)
    text = re.sub(r"dependencies#\d+\s*=[^\r\n]*\r?\n", "", text)
    deps = "".join("dependencies#%d = %s\n" % (i, d) for i, d in enumerate(DEPS + [target["dep"]]))
    text = text.replace("[project]\n", "[project]\n" + deps, 1)
    if target.get("stub"):
        # The code asks for the Bridge by name and Bob wants to find every module it reads about.
        stub = os.path.join(stage, *target["stub"].split("/"))
        os.makedirs(os.path.dirname(stub), exist_ok=True)
        open(stub, "w", encoding="utf-8", newline="\n").write("return false\n")
    if bench:
        text += "\n[void]\nbench = 1\n"
    open(path, "w", encoding="utf-8", newline="\n").write(text)


def libs_ready(stage, target):
    """Библиотеки уже скачаны? Имя файла начинается с SHA-1 адреса."""
    lib = os.path.join(stage, ".internal", "lib")
    os.makedirs(lib, exist_ok=True)
    ready = True
    for url in DEPS + [target["dep"]]:
        prefix = hashlib.sha1(url.encode()).hexdigest()
        if glob.glob(os.path.join(lib, prefix + "-*.zip")):
            continue
        found = glob.glob(os.path.join(ROOT, ".internal", "lib", prefix + "-*.zip"))
        if found:
            shutil.copy2(found[0], lib)
        else:
            ready = False
    return ready


def main():
    args = sys.argv[1:]
    names = [a for a in args if not a.startswith("--")]
    if len(names) != 1 or names[0] not in TARGETS:
        sys.exit(__doc__)
    name, debug, bench = names[0], "--debug" in args, "--bench" in args
    if bench and "--zip" in args:
        sys.exit("Замерную сборку не выкладывают: --bench без --zip")
    target = TARGETS[name]
    java, jar = find_defold()
    start = time.time()

    stage = os.path.join(tempfile.gettempdir(), "void-clash-build", name)
    os.makedirs(stage, exist_ok=True)
    sync(ROOT, stage)
    configure(stage, target, bench)
    out = os.path.join(stage, "dist")
    shutil.rmtree(out, ignore_errors=True)
    steps = (["resolve"] if not libs_ready(stage, target) else []) + ["build", "bundle"]
    cmd = [java, "-cp", jar, "com.dynamo.bob.Bob", "--root", stage, "--platform", "wasm-web",
           "--architectures", "wasm-web", "--archive", "--variant", "debug" if debug else "release",
           "--bundle-output", out] + steps
    res = subprocess.run(cmd, cwd=stage, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if res.returncode != 0:
        print((res.stdout + "\n" + res.stderr)[-6000:])
        sys.exit("Сборка не прошла, код %d" % res.returncode)

    index = glob.glob(os.path.join(out, "*", "index.html"))
    if not index:
        sys.exit("В сборке нет index.html")
    html = open(index[0], encoding="utf-8").read()
    for text in target["must"]:
        if text not in html:
            sys.exit("В index.html нет «%s»" % text)
    for text in target["never"]:
        if text in html:
            sys.exit("В index.html лишнее: «%s»" % text)

    dest = os.path.join(ROOT, "dist", "web", name + ("_debug" if debug else "_bench" if bench else ""))
    shutil.rmtree(dest, ignore_errors=True)
    shutil.copytree(os.path.dirname(index[0]), dest)
    for extra in target["drop"]:
        if os.path.exists(os.path.join(dest, extra)):
            os.remove(os.path.join(dest, extra))
    files = [os.path.join(b, f) for b, _, fs in os.walk(dest) for f in fs]
    print("%s: %.1f МБ, %.0f с" % (dest, sum(map(os.path.getsize, files)) / 1048576, time.time() - start))

    if "--zip" in args:
        path = os.path.join(ROOT, target["zip"])
        with zipfile.ZipFile(path, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
            for f in sorted(files):
                z.write(f, os.path.relpath(f, dest).replace("\\", "/"))
        print("%s: %.2f МБ" % (path, os.path.getsize(path) / 1048576))


if __name__ == "__main__":
    main()
