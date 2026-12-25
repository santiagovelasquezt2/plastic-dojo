"""Print combat_pose_probe.gd logs as reference-ordered columns.
python3 game/tools/combat_pose_table.py LOG fighter tick[,tick...]
Lead/rear legs and arms are facing side / far side. Knee and elbow rows are world angles."""
import sys


def load(path, who=0):
    rows = {}
    for line in open(path):
        if not line.startswith('[POSE]'):
            continue
        v = line.split()[1:]
        v = ' '.join(v).split(',')
        if int(v[1]) != who:
            continue
        a = [int(x) for x in v[8:18]]
        left = int(v[4]) > 0
        lead, rear = (0, 2) if left else (2, 0)
        rows[int(v[0])] = dict(action=v[2], frame=float(v[3]), x=float(v[5]), y=float(v[6]), hip=float(v[7]) / 1.70,
                               trunk=a[0], head=a[1], lua=a[2 + lead], lfa=a[3 + lead], rua=a[2 + rear], rfa=a[3 + rear],
                               lt=a[6 + lead], ls=a[7 + lead], rt=a[6 + rear], rs=a[7 + rear],
                               load=(float(v[18]) / 1.7, float(v[19]) / 1.7), held=int(v[20]))
    return rows


COLS = ['trunk', 'head', 'lua', 'lfa', 'rua', 'rfa', 'lt', 'ls', 'rt', 'rs']
if __name__ == '__main__':
    rows = load(sys.argv[1], int(sys.argv[2]))
    ticks = [int(t) for t in sys.argv[3].split(',')] if len(sys.argv) > 3 else sorted(rows)
    print('  t action        fr ' + ' '.join('%5s' % c for c in COLS) + '  hip/H  load/H')
    for t in ticks:
        r = rows[t]
        print('%3d %-12s %4.0f ' % (t, r['action'], r['frame']) + ' '.join('%5d' % r[c] for c in COLS)
              + '  %.2f  %+.2f,%+.2f%s x%.2f' % (r['hip'], *r['load'], ' held' if r['held'] else '', r['x']))
