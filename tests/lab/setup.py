"""Build the isolated live-engine lab for Trophy Case: a portable copy of
./engine, the imported Crystal cache, and the Live zips the lab loads beside
this mod (Trainer Journey, because tests/lab/common.lua asks for its exports;
UI Theme, because the captures are for its VANILLA review).

    python tests/lab/setup.py     # once: engine, Crystal cache, the Live zips
    python tests/lab/run.py       # the capture case, against THIS repo's tree

Trophy Case itself is copied fresh from this repo by run.py on every run, so
the captures always show the working tree rather than a stale zip.

Pattern: Acquisitions' lab (tests/lab/setup.py), which is the
mod-test-lab design by way of the Johto Quest Pack; common.lua is its helper,
copied unchanged.
"""
from pathlib import Path
import argparse, hashlib, json, shutil, zipfile

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parents[1]
ENGINE = REPO.parent / 'engine'
CACHE = Path.home() / 'AppData/Roaming/pokemon-love2d/crystal'
CURRENT = REPO.parent / 'current'
GAME = ROOT / 'game'
sha = lambda p: hashlib.sha256(p.read_bytes()).hexdigest()

ap = argparse.ArgumentParser()
ap.add_argument('--tj', default='')
ap.add_argument('--ui', default='')
ap.add_argument('--cache', default='', help='a ready rom-cache-v18-crystal8 directory')
ap.add_argument('--rebuild', action='store_true')
args = ap.parse_args()

if (ROOT / 'snapshot.json').exists() and not args.rebuild:
    print('Snapshot exists. Pass --rebuild to replace it.')
    raise SystemExit(0)


def newest(prefix):
    # Sort by VERSION NUMBER, not lexically: '0.1.9' sorts after '0.1.60'
    # as text and would pin the older build. (The 2026-12-06 miss was a
    # stale snapshot rather than this, but the trap is real and cheap to
    # close while here.)
    def _ver(p):
        stem = p.stem[len(prefix) + 1:]
        return [int(n) if n.isdigit() else -1 for n in stem.split('.')]
    builds = sorted(CURRENT.glob(prefix + '-*.zip'), key=_ver)
    assert builds, f'no {prefix} zip in {CURRENT}'
    return builds[-1]


tj = Path(args.tj) if args.tj else newest('trainer_journey')
ui = Path(args.ui) if args.ui else newest('ui_theme')

if GAME.exists():
    shutil.rmtree(GAME)
GAME.mkdir(parents=True)
for folder in ['src', 'assets', 'data']:
    shutil.copytree(ENGINE / folder, GAME / folder)
for name in ['main.lua', 'conf.lua']:
    shutil.copyfile(ENGINE / name, GAME / name)
# generated cache only -- never a save, an option file or a mod
for folder in ['data', 'assets']:
    src = CACHE / folder / 'generated'
    if src.exists():
        dst = GAME / folder / 'generated'
        if dst.exists():
            shutil.rmtree(dst)
        shutil.copytree(src, dst)

# The imported ROM cache the engine boots from. Engine 0.4.0 wants format
# rom-cache-v18-crystal8; the INSTALLED game's cache under %APPDATA% is still
# v12, and a lab given that one sits in the ROM importer forever -- empty
# engine.log, killed at the timeout, which is exactly how this lab failed on
# 2026-11-10. So take a ready v18 cache, and refuse
# rather than build a lab that will hang.
WANT = 'rom-cache-v18-crystal8'
sources = [Path(args.cache)] if args.cache else [
    Path.home() / 'tmc-worktrees/checker-lab-040/game/crystal',
    CACHE,
]
for src in sources:
    marker = src / 'rom-cache.complete'
    if marker.exists() and marker.read_text(encoding='utf8').startswith(WANT):
        shutil.copytree(src, GAME / 'crystal')
        rom_cache = src
        break
else:
    raise SystemExit(
        f'REFUSED: no {WANT} cache found in ' + ', '.join(str(s) for s in sources) +
        '\nPass --cache <dir>, or re-import with POKEPORT_IMPORT_ROM=<Crystal gbc> '
        'POKEPORT_IMPORT_ONLY=1 POKEPORT_FORCE_IMPORT=1 (needs '
        'tools/rom_manifest_crystal.json; Crystal Rev 1 is in '
        r'C:\Users\dwitt\Desktop\gen1recomp-win64).')

mods = GAME / 'mods'
mods.mkdir(exist_ok=True)
for zip_path in (tj, ui):
    with zipfile.ZipFile(zip_path) as z:
        name = json.loads(z.read('manifest.json'))['id']
        out = mods / name
        out.mkdir(parents=True, exist_ok=True)
        z.extractall(out)

snapshot = {
    'engine': str(ENGINE),
    'crystal_cache': str(rom_cache),
    'rom_cache_format': (rom_cache / 'rom-cache.complete').read_text(encoding='utf8').strip(),
    'trainer_journey': {'zip': tj.name, 'sha256': sha(tj)},
    'ui_theme': {'zip': ui.name, 'sha256': sha(ui)},
}
(ROOT / 'snapshot.json').write_text(json.dumps(snapshot, indent=2) + '\n',
                                    encoding='utf8', newline='\n')
print('lab built:', GAME)
for key in ('trainer_journey', 'ui_theme'):
    print(f"  {key}: {snapshot[key]['zip']} {snapshot[key]['sha256'][:12]}")
