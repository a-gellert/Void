import re
import sys

def get_keys(path):
    with open(path, 'r', encoding='utf-8') as f:
        text = f.read()
    # remove comments
    text = re.sub(r'--.*', '', text)
    # remove strings
    cleaned = re.sub(r'"(?:[^"\\]|\\.)*"', '""', text)
    cleaned = re.sub(r"'(?:[^'\\]|\\.)*'", "''", cleaned)
    # find identifiers before =
    keys = set(re.findall(r'\b([a-zA-Z0-9_]+)\s*=', cleaned))
    keys.discard('return')
    keys.discard('local')
    keys.discard('M')
    return keys

en = get_keys('data/lang/en.lua')
ru = get_keys('data/lang/ru.lua')
pt = get_keys('data/lang/pt.lua')
tr = get_keys('data/lang/tr.lua')

print(f"Total keys -> EN: {len(en)}, RU: {len(ru)}, PT: {len(pt)}, TR: {len(tr)}")

missing_ru = en - ru
missing_pt = en - pt
missing_tr = en - tr

if missing_ru:
    print(f"Missing in RU: {sorted(list(missing_ru))}")
if missing_pt:
    print(f"Missing in PT: {sorted(list(missing_pt))}")
if missing_tr:
    print(f"Missing in TR: {sorted(list(missing_tr))}")

extra_ru = ru - en
extra_pt = pt - en
extra_tr = tr - en
if extra_ru:
    print(f"Extra in RU: {sorted(list(extra_ru))}")
if extra_pt:
    print(f"Extra in PT: {sorted(list(extra_pt))}")
if extra_tr:
    print(f"Extra in TR: {sorted(list(extra_tr))}")

if not (missing_ru or missing_pt or missing_tr):
    print("ALL 4 LANGUAGES HAVE 100% KEY PARITY!")
