"""The tests that need neither a window nor the mock server, one after another; run.ps1 runs this beside the window tests.
python tests/server.py <repo copy> <venv python>   ->  exit code = number of failed scripts"""
import os
import subprocess
import sys

root, vpy = sys.argv[1], sys.argv[2]
have = os.path.exists(vpy)
fail = 0


def run(py, name, *args):
    global fail
    print('--- ' + name, flush=True)
    if subprocess.run([py, '-X', 'utf8', os.path.join(root, 'tests', name), *args], stderr=subprocess.STDOUT).returncode:
        fail += 1
        print('FAIL  ' + name, flush=True)


for n in ('tdtn.py', 'tkd.py', 'culvert.py'):
    run(sys.executable, n, root)
if have:
    run(vpy, 'ifc.py', root)
    for n in ('com.py', 'mem.py', 'fast.py', 'fontfix.py'):
        run(vpy, n)
    run(vpy, 'kcs.py', root)
else:
    print('SKIP  ifc, com, mem, fast, fontfix, kcs (server not installed)')
sys.exit(fail)
