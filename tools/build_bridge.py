#!/usr/bin/env python3
"""Старое имя команды. Сборка для Яндекс Игр, CrazyGames и VK теперь в tools/build.py."""
import os
import subprocess
import sys

sys.exit(subprocess.call([sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)), "build.py"), "bridge", "--zip"]))
