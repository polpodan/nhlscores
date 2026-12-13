"""Check the interface translations.

Lists every text marked for translation (qsTr in QML, tr in Python) and
reports, for each language file in nhlscores/i18n/, the texts it lacks, the
ones no longer used and placeholders (%1, %2…) that do not match.

    python tools/i18n_check.py
"""
import ast, glob, re, json, sys
from pathlib import Path
root = str(Path(__file__).resolve().parent.parent / "nhlscores")
keys = []
def add(k):
    if k not in keys: keys.append(k)
lit = r'"((?:[^"\\]|\\.)*)"'
for f in sorted(glob.glob(root + '/ui/**/*.qml', recursive=True)):
    src = open(f).read()
    for m in re.finditer(r'qsTr\(\s*' + lit + r'(?:\s*,\s*' + lit + r')?', src):
        add(m.group(1) + ("|" + m.group(2) if m.group(2) else ""))
for f in sorted(glob.glob(root + '/*.py')):
    tree = ast.parse(open(f).read())
    for node in ast.walk(tree):
        if isinstance(node, ast.Call) and getattr(node.func, 'id', None) == 'tr' and node.args:
            hint = next((kw.value.value for kw in node.keywords if kw.arg == 'hint'), None)
            first = node.args[0]
            consts = [n.value for n in ast.walk(first) if isinstance(n, ast.Constant) and isinstance(n.value, str)]
            for c in consts:
                add(c + ("|" + hint if hint else ""))
        # dictionaries whose values are translated at lookup time
    for fn in ('_shot_type', '_penalty_description'):
        for node in ast.walk(tree):
            if isinstance(node, ast.FunctionDef) and node.name == fn:
                for d in ast.walk(node):
                    if isinstance(d, ast.Dict):
                        for v in d.values:
                            if isinstance(v, ast.Constant): add(v.value)
problems = 0
for path in sorted(Path(root, "i18n").glob("*.json")):
    table = json.loads(path.read_text(encoding="utf-8"))
    missing = [k for k in keys if k not in table]
    unused = [k for k in table if k not in keys]
    placeholders = [k for k in keys if k in table
                    and sorted(re.findall(r"%\d", k.split("|")[0])) != sorted(re.findall(r"%\d", table[k]))]
    problems += len(missing) + len(placeholders)
    print(f"{path.stem}: {len(table)} texts, {len(missing)} missing, {len(unused)} unused, {len(placeholders)} placeholder mismatches")
    for k in missing: print("  missing:", k)
    for k in unused: print("  unused:", k)
    for k in placeholders: print("  placeholders:", k)
print(f"{len(keys)} texts marked for translation")
sys.exit(1 if problems else 0)
