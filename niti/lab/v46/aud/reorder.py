# Reorder levels inside each chapter so difficulty grows (plan step 10).
#   python3 reorder.py            -> show the proposal and the curve flags before/after
#   python3 reorder.py --apply    -> rewrite src/levels.js in the new order (whole lines move, nothing else changes)
# Rules: the chapter opener stays first, the finale (role Ф) stays last, breathers (П) keep their slots;
# a lesson (У) comes before every level that uses a mechanic the lesson introduces; the rest go by the
# audit's difficulty index (scores.json), a lesson just before its first dependant.
import json, csv, sys, statistics as st
ROOT = '../../../'
LV = ROOT + 'src/levels.js'
lines = open(LV).read().split('\n')
def _lv(l):
    t = l.strip().rstrip(',')
    if not t.startswith('{'): return None
    try: x = json.loads(t)
    except Exception: return None
    return x if 'id' in x else None
pos = [i for i, l in enumerate(lines) if _lv(l)]
L = [_lv(lines[i]) for i in pos]
SC = json.load(open('scores.json'))
hard = {s['id']: s['hard'] for s in SC}
verbs = {s['id']: s['m']['verbs'] for s in SC}
role = {r[0]: r[1] for r in csv.reader(open('judg.tsv'), delimiter='\t')}

def feats(x):
    f = set()
    for k, n in (('weights', 'weight'), ('hooks', 'hook'), ('rigs', 'rig'), ('wires', 'wire'), ('harps', 'harp'), ('blades', 'blade'),
                 ('dark', 'dark'), ('lightRule', 'light'), ('planks', 'plank'), ('handles', 'handle'), ('master', 'master'),
                 ('fans', 'fan'), ('movers', 'mover'), ('pools', 'pool')):
        if x.get(k): f.add(n)
    for p in x.get('platforms', []):
        for v in p[4:]:
            if isinstance(v, str):
                for w in v.split():
                    if w in ('plate', 'slide', 'gate', 'pad'): f.add(w)
    for s in x.get('strings', []):
        for k, n in (('cable', 'cable'), ('p2', 'pair'), ('pul', 'pulley'), ('elastic', 'elastic'), ('harden', 'harden'), ('rig', 'rig')):
            if k in s: f.add(n)
    for h in x.get('hooks', []):
        if isinstance(h, dict) and 'rig' in h: f.add('hook-rig')
        if isinstance(h, dict) and 'k' in h: f.add('hook-plank')
    if any(p.get('fragile') for p in x.get('puppets', [])): f.add('fragile')
    for w in x.get('weights', []):
        f.add('balloon' if w.get('lift') else 'sandbag')
    for h in x.get('hooks', []):
        if isinstance(h, list) and len(h) >= 6: f.add('rubber-hook')
    for r in x.get('rigs', []):
        if r.get('t'): f.add('rig:' + r['t'])
    if len(x.get('puppets', [])) > 1: f.add('multi')
    for v in verbs.get(x['id'], []):
        for w in v.split('+'): f.add('verb:' + w)
    if x.get('lesson'): f.add('verb:' + x['lesson'])
    return f

F = {x['id']: feats(x) for x in L}
chs = sorted(set(x['ch'] for x in L))
seen_before = set()
new_order = []
report = []

def flags(ids):
    out = []
    for k, i in enumerate(ids):
        nb = [hard[ids[q]] for q in (k - 2, k - 1, k + 1, k + 2) if 0 <= q < len(ids)]
        d = hard[i] - st.mean(nb)
        if d >= 3: out.append(i + '↑')
        elif d <= -3 and role.get(i) not in ('У', 'П'): out.append(i + '↓')
    return out

def descents(ids):
    return sum(1 for a, b in zip(ids, ids[1:]) if hard[b] < hard[a] - 1.5 and role.get(b) not in ('У', 'П'))

for c in chs:
    ids = [x['id'] for x in L if x['ch'] == c]
    lessons = [i for i in ids if role.get(i) == 'У']
    intro = {}
    taken = set(seen_before)
    for u in lessons:
        intro[u] = F[u] - taken
        taken |= F[u]
    deps = {i: set() for i in ids}
    for i in ids:
        for u in lessons:
            if u != i and F[i] & intro[u] and (role.get(i) != 'У' or ids.index(u) < ids.index(i)):
                deps[i].add(u)
    first, last = ids[0], ids[-1] if role.get(ids[-1]) == 'Ф' else None
    fixed = {k: i for k, i in enumerate(ids) if role.get(i) == 'П'}
    fixed[0] = first
    if last: fixed[len(ids) - 1] = last
    free = [i for i in ids if i not in fixed.values()]
    # key: own index; a lesson takes the smallest key among itself and its dependants
    key = {i: hard[i] for i in free}
    for u in lessons:
        if u in key:
            ds = [key[i] for i in free if u in deps[i]]
            if ds: key[u] = min(key[u], min(ds)) - 0.01
    placed = set(fixed.values())
    seq = []
    pool = list(free)
    while pool:
        ready = [i for i in pool if all(d in placed or d in seq for d in deps[i])]
        if not ready: ready = pool[:]  # a cycle: fall back to index order
        nxt = min(ready, key=lambda i: (key[i], ids.index(i)))
        seq.append(nxt); pool.remove(nxt)
    out = []
    it = iter(seq)
    for k in range(len(ids)):
        out.append(fixed[k] if k in fixed else next(it))
    # check the opener and fixed slots still respect dependencies
    bad = [(i, d) for k, i in enumerate(out) for d in deps[i] if out.index(d) > k]
    report.append((c, ids, out, bad))
    new_order += out
    for i in ids: seen_before |= F[i]

for c, ids, out, bad in report:
    avg = st.mean(hard[i] for i in ids)
    print('ch%d avg %.2f' % (c, avg))
    print('  now ', ' '.join('%s%s%.1f' % (i, role.get(i, '?'), hard[i]) for i in ids), '| flags', flags(ids), 'drops', descents(ids))
    print('  new ', ' '.join('%s%s%.1f' % (i, role.get(i, '?'), hard[i]) for i in out), '| flags', flags(out), 'drops', descents(out), ('DEP!' + str(bad)) if bad else '')

if '--apply' in sys.argv:
    by = {L[k]['id']: lines[p] for k, p in enumerate(pos)}
    new_lines = list(lines)
    # keep each slot's trailing comma style: take the line text, fix the comma to match the slot
    for k, p in enumerate(pos):
        t = by[new_order[k]]
        had = lines[p].rstrip().endswith(',')
        t = t.rstrip()
        if t.endswith(',') and not had: t = t[:-1]
        if not t.endswith(',') and had: t = t + ','
        new_lines[p] = t
    open(LV, 'w').write('\n'.join(new_lines))
    print('applied', len(new_order))
