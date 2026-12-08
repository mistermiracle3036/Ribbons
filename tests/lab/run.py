"""Real-engine captures of the Ribbons screens.

    python tests/lab/setup.py     # once
    python tests/lab/run.py       # all cases, against THIS repo's tree
    python tests/lab/run.py ribbons_list

Cases (the list-with-text-box layout):
  ribbons_list   KantoRibbonsDetail on a Pokemon carrying many ribbons
  ribbons_anima  check the actual GBC panel paper under ANIMA and VANILLA

Adapted from Trophy-Case/tests/lab, whose common.lua and
prelude.lua are copied here unchanged -- read out of that repo, written
only into this one.

Launches through exchange/offscreen.py, never subprocess directly: the
engine runs on the hidden tooling desktop so a capture run cannot take
focus from the desktop.
"""
from pathlib import Path
import os, shutil, subprocess, sys, time

ROOT = Path(__file__).resolve().parent
REPO = ROOT.parents[1]
WORK = REPO.parent
LOVE = Path.home() / 'Documents/Codex/2026-09-04/wo/work/love/lovec.exe'
CASES = ['ribbons_list', 'ribbons_anima']

sys.path.insert(0, str(WORK / 'exchange'))
from offscreen import popen_hidden            # noqa: E402

cases = sys.argv[1:] or CASES
assert (ROOT / 'snapshot.json').exists(), 'Run tests/lab/setup.py first.'

target = ROOT / 'game/mods/kanto_ribbons'
if target.exists():
    shutil.rmtree(target)
for p in REPO.rglob('*'):
    rel = p.relative_to(REPO).as_posix()
    if not p.is_file() or rel.startswith('.git') or rel.startswith('tests/'):
        continue
    dest = target / rel
    dest.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(p, dest)

failed, made = [], []
for case in cases:
    out = ROOT / 'runs' / (time.strftime('%Y%m%d-%H%M%S') + '-' + case)
    out.mkdir(parents=True)
    env = {k: v for k, v in os.environ.items() if not k.startswith('POKEPORT_')}
    env.update(POKEPORT_IDENTITY='kanto-ribbons-lab', POKEPORT_GAME='crystal',
               POKEPORT_SPEED='4', POKEPORT_DRIVER=str(ROOT / (case + '.lua')),
               MOD_LAB_CASE=case, MOD_LAB_ROOT=str(ROOT),
               MOD_LAB_RESULT=str(out / 'result.txt'), MOD_LAB_OUTPUT=str(out),
               MOD_LAB_CAPTURE='1')
    with (out / 'engine.log').open('w', encoding='utf-8') as log:
        proc = popen_hidden([str(LOVE), str(ROOT / 'game')], cwd=str(ROOT / 'game'),
                            env=env, stdout=log)
        try:
            code = proc.wait(timeout=int(os.environ.get('MOD_LAB_TIMEOUT', '90')))
        except subprocess.TimeoutExpired:
            proc.kill()
            code = 124
    res = (out / 'result.txt').read_text() if (out / 'result.txt').exists() else 'FAIL no result'
    shots = sorted(p.name for p in out.glob('*.png'))
    ok = code == 0 and res.startswith('PASS') and shots
    print('%-4s %-13s %s' % ('ok' if ok else 'FAIL', case,
                             ', '.join(shots) if ok else
                             'engine exit %s; %s; log %d bytes'
                             % (code, res.splitlines()[0],
                                (out / 'engine.log').stat().st_size)))
    if ok:
        made.extend(out / s for s in shots)
    else:
        failed.append(case)

for p in made:
    print('   ', p)
print('%d/%d cases passed' % (len(cases) - len(failed), len(cases)))
raise SystemExit(1 if failed else 0)
