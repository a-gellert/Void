#!/usr/bin/env python3
"""
Dedicated build script for Playgama Bridge (Yandex Games, CrazyGames, VK, etc.).
Builds release bundle using Defold Bob and packages web_bridge_release.zip
with index.html strictly at the archive root.
"""

import os
import sys
import shutil
import zipfile
import subprocess
import re

JAVA_EXE = "D:/Programs/Defold/packages/jdk-25.0.4.1+1/bin/java.exe"
BOB_JAR = "D:/Programs/Defold/packages/defold-ee283d4dad9fa451dd6399d83602e1dc25133681.jar"
PROJECT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
GAME_PROJECT = os.path.join(PROJECT_DIR, "game.project")
BRIDGE_TEMPLATE = "/res/web/engine_template.html"
BRIDGE_DEP = "https://github.com/playgama/bridge-defold/archive/refs/tags/v2.4.0.zip"
OUTPUT_DIR = os.path.join(PROJECT_DIR, "dist", "html5_bridge")
OUTPUT_ZIP = os.path.join(PROJECT_DIR, "web_bridge_release.zip")

def update_game_project():
    print("[1/5] Configuring game.project for Playgama Bridge...")
    with open(GAME_PROJECT, "r", encoding="utf-8") as f:
        content = f.read()

    # Set htmlfile = /res/web/engine_template.html under [html5]
    if "htmlfile =" in content:
        content = re.sub(r"htmlfile\s*=\s*[^\r\n]+", f"htmlfile = {BRIDGE_TEMPLATE}", content)
    else:
        content = content.replace("[html5]\n", f"[html5]\nhtmlfile = {BRIDGE_TEMPLATE}\n")

    # Set dependencies for Playgama Bridge
    lines = content.splitlines()
    new_lines = []
    for line in lines:
        if line.strip().startswith("dependencies#"):
            continue
        new_lines.append(line)
        if line.strip() == "[project]":
            new_lines.append("dependencies#0 = https://github.com/Insality/defold-event/archive/refs/tags/21.zip")
            new_lines.append("dependencies#1 = https://github.com/Insality/druid/archive/refs/tags/1.3.0.zip")
            new_lines.append(f"dependencies#2 = {BRIDGE_DEP}")

    new_content = "\n".join(new_lines) + "\n"
    with open(GAME_PROJECT, "w", encoding="utf-8") as f:
        f.write(new_content)
    print("      Set htmlfile =", BRIDGE_TEMPLATE)
    print("      Set dependencies#2 =", BRIDGE_DEP)

def run_bob():
    print("[2/5] Running Bob resolver and bundler (wasm-web, wasm_pthread-web)...")
    # Clean extender cache if it belongs to Poki SDK
    cache_zip = os.path.join(PROJECT_DIR, ".internal", "cache", "wasm-web", "build.zip")
    should_clear = False
    if os.path.exists(cache_zip):
        try:
            with zipfile.ZipFile(cache_zip, "r") as zf:
                should_clear = any("pokisdk" in n.lower() for n in zf.namelist())
        except Exception:
            should_clear = True
    if should_clear:
        print("      Clearing Poki SDK extender cache for Bridge build...")
        shutil.rmtree(os.path.join(PROJECT_DIR, ".internal", "cache", "wasm-web"), ignore_errors=True)
        shutil.rmtree(os.path.join(PROJECT_DIR, ".internal", "cache", "wasm_pthread-web"), ignore_errors=True)

    lib_dir = os.path.join(PROJECT_DIR, ".internal", "lib")
    if os.path.exists(lib_dir):
        shutil.rmtree(lib_dir, ignore_errors=True)
    build_cache = os.path.join(PROJECT_DIR, "build")
    if os.path.exists(build_cache):
        shutil.rmtree(build_cache, ignore_errors=True)
    if os.path.exists(OUTPUT_DIR):
        shutil.rmtree(OUTPUT_DIR, ignore_errors=True)
    os.makedirs(OUTPUT_DIR, exist_ok=True)

    cmd = [
        JAVA_EXE,
        "-cp", BOB_JAR,
        "com.dynamo.bob.Bob",
        "--platform=wasm-web",
        "--architectures=wasm-web,wasm_pthread-web",
        "--archive",
        "--variant=release",
        f"--bundle-output={OUTPUT_DIR}",
        "distclean", "resolve", "build", "bundle"
    ]

    print("      Running:", " ".join(cmd))
    res = subprocess.run(cmd, cwd=PROJECT_DIR, capture_output=True, text=True)
    if res.returncode != 0:
        print("ERROR: Bob build failed!")
        print("STDOUT:\n", res.stdout[-2000:])
        print("STDERR:\n", res.stderr[-2000:])
        sys.exit(res.returncode)
    print("      Bob bundle completed successfully.")

def locate_bundle_dir():
    for root, dirs, files in os.walk(OUTPUT_DIR):
        if "index.html" in files:
            return root
    raise RuntimeError(f"Could not find index.html in {OUTPUT_DIR}")

def verify_bundle(bundle_dir):
    print(f"[3/5] Verifying bundle at: {bundle_dir}")
    index_html = os.path.join(bundle_dir, "index.html")
    if not os.path.isfile(index_html):
        raise RuntimeError("index.html missing from bundle!")
    with open(index_html, "r", encoding="utf-8") as f:
        html = f.read()

    checks = [
        ("Playgama Bridge JS", "playgama-bridge.js"),
        ("dmloader.js", "dmloader.js"),
        ("Canvas Container", "canvas-container"),
    ]
    for label, substr in checks:
        if substr in html:
            print(f"      [OK] {label}")
        else:
            raise RuntimeError(f"Bundle verification failed: '{substr}' not found in index.html!")

def package_zip(bundle_dir):
    print(f"[4/5] Packaging {OUTPUT_ZIP} with files strictly at ROOT...")
    if os.path.exists(OUTPUT_ZIP):
        os.remove(OUTPUT_ZIP)

    file_count = 0
    with zipfile.ZipFile(OUTPUT_ZIP, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
        for root, dirs, files in os.walk(bundle_dir):
            for f in sorted(files):
                abs_path = os.path.join(root, f)
                rel_path = os.path.relpath(abs_path, bundle_dir).replace("\\", "/")
                zf.write(abs_path, arcname=rel_path)
                file_count += 1

    size_mb = os.path.getsize(OUTPUT_ZIP) / (1024 * 1024)
    print(f"      Packaged {file_count} files into {OUTPUT_ZIP} ({size_mb:.2f} MB)")

def verify_zip():
    print("[5/5] Inspecting zip archive structure...")
    with zipfile.ZipFile(OUTPUT_ZIP, "r") as zf:
        namelist = zf.namelist()
        if "index.html" not in namelist:
            raise RuntimeError("CRITICAL: 'index.html' is NOT at the root of the archive!")
        print("      [OK] 'index.html' is at root of archive (/index.html).")
        print("      Archive entries preview:")
        for name in namelist[:10]:
            print("       -", name)
        if len(namelist) > 10:
            print(f"       ... and {len(namelist) - 10} more files.")

if __name__ == "__main__":
    try:
        update_game_project()
        run_bob()
        b_dir = locate_bundle_dir()
        verify_bundle(b_dir)
        package_zip(b_dir)
        verify_zip()
        print("\n>>> SUCCESS: web_bridge_release.zip is ready for submission! <<<")
    except Exception as e:
        print(f"\nFATAL: Build failed with exception: {e}")
        sys.exit(1)
