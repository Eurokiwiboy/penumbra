# P8: per launch, whether the status item had a window the system reports visible (occlusionState) on each display.
import re, sys
for path in sys.argv[1:]:
    launches = open(path).read().split('launch ')[1:]
    ext = builtin = logged = 0
    for b in launches:
        ws = re.findall(r'frame=\{\{(-?\d+), (-?\d+)\}, \{(\d+), (\d+)\}\} isVisible=(\d) occlusionVisible=(\d) screen=(.*)', b)
        logged += bool(ws)
        ext += any(ov == '1' and s.startswith('SAMSUNG') for *_, ov, s in ws)
        builtin += any(ov == '1' and s.startswith('Built') for *_, ov, s in ws)
    print(f"{path}: launches {len(launches)}, traced {logged}, visible on external {ext}, visible on built-in {builtin}")
