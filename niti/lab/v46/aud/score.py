# Scores every level by the rubric: objective criteria from the simulation audit, expert ones from judg.tsv.
import json, csv, subprocess, statistics as st
rows = {json.loads(l)['id']: json.loads(l) for l in open('all.jsonl')}
J = {r['id']: r for r in csv.DictReader(open('judg.tsv'), delimiter='\t')}
meta = json.loads(subprocess.check_output(['node', '-e', '''
const L=require("../../../src/levels.js");
console.log(JSON.stringify(L.map((l,i)=>({i,id:l.id,ch:l.ch,name:l.name,hint:l.hint,note:l.note,dark:!!l.dark,big:!!l.size,
 harps:(l.harps||[]).length,planks:(l.planks||[]).length,cable:l.strings.some(s=>s.cable),puppets:l.puppets.length}))))''']))
BROKEN = {}  # k07, big2, hp4, bk38 fixed in v46 (plan step 1)
MECH = ['hook', 'bounce', 'press', 'blade', 'popped', 'thrown', 'yank', 'fan', 'master', 'valve', 'rope', 'splash']
W = {'K1': 3, 'K2': 2, 'K3': 2, 'K4': 2, 'K5': 2, 'K6': 3, 'K7': 1, 'K8': 2, 'K9': 1}
out = []
for m in meta:
    r, j = rows[m['id']], J[m['id']]
    acts = r['sol']['acts']
    need = sum(1 for d in r['drops'] if d == 'need') if acts > 1 else 1
    order_m = 1 if acts >= 2 and r['order'] is not None and r['order'] <= 0.1 else 0
    time_m = 1 if r['time'] <= 0.3 else 0
    mech = sorted({k for k in r['ev'] if k in MECH})
    D = need + order_m + time_m + len(mech)
    K = {}
    K['K1'] = int(j['K1'])
    rand = r['rand']
    K['K2'] = 3 if rand < 0.03 else 2 if rand < 0.10 else 1 if rand < 0.25 else 0
    if r['bigSwipe'] is not None: K['K2'] = min(K['K2'], 1)
    if r['nothing']: K['K2'] = 0
    K['K3'] = 0 if D <= 2 else 1 if D == 3 else 2 if D <= 5 else 3
    K['K4'] = int(j['K4'])
    mw = r['minW']
    K['K5'] = 3 if mw >= 0.30 else 2 if mw >= 0.20 else 1 if mw >= 0.12 else 0
    K['K6'] = int(j['K6'])
    gap, T = r['gap'], r['sol']['t']
    K['K7'] = 3 if gap <= 1.5 and T <= 5 else 2 if gap <= 2.5 and T <= 7 else 1 if gap <= 4 and T <= 10 else 0
    K['K8'] = int(j['K8'])
    qs = []
    if rand >= 0.01: qs.append(r['randAll'] / rand)
    elif r['time'] >= 0.02: qs.append(r['timeAll'] / r['time'])
    ws = [w['ws'] / w['w'] for w in r['windows'] if not w['open'] and w['w'] > 0]
    if ws: qs.append(min(ws))
    s = min(qs) if qs else None
    K['K9'] = 1 if s is None else 3 if s <= 0.5 else 2 if s <= 0.75 else 1 if s <= 0.9 else 0
    total = round(sum(W[k] * K[k] for k in W) / (3 * sum(W.values())) * 100)
    role = j['role']
    flags = []
    if m['id'] in BROKEN: flags.append('F5')
    if rand >= 0.25 and acts > 1: flags.append('F1')
    if r['nothing'] or (r['bigSwipe'] is not None and acts > 1): flags.append('F3')
    if K['K6'] == 0: flags.append('F4')
    if mw < 0.12: flags.append('F2')
    if gap > 3.0 or T > 8: flags.append('F6')
    if 0.12 <= mw < 0.20: flags.append('F8')
    interest = min(K['K1'], K['K6'], K['K8'])
    if total >= 80 and K['K1'] >= 2 and K['K6'] >= 2 and K['K8'] >= 2: base = 'Сильный'
    elif total >= 65 and interest >= 1: base = 'Хороший'
    elif total >= 50: base = 'Доработать'
    else: base = 'Переделать'
    if K['K6'] == 0 and total < 70: base = 'Переделать'
    if 'F5' in flags: verdict = 'Починить'
    elif role == 'П':
        verdict = 'Передышка ок' if K['K4'] >= 2 and K['K7'] >= 2 else 'Доработать'
    elif role == 'У':
        verdict = ('Сильный' if base == 'Сильный' else 'Урок ок') if K['K4'] >= 2 and K['K7'] >= 2 and not set(flags) & {'F3', 'F1'} else 'Доработать'
    elif role in ('Ф', 'И'):
        ok = K['K3'] >= 2 and K['K8'] >= 3 and K['K6'] >= 2 and K['K1'] >= 2
        verdict = base if ok and base in ('Сильный', 'Хороший') else ('Переделать' if base == 'Переделать' else 'Доработать')
    else:
        verdict = base
    if set(flags) & {'F1', 'F3'} and verdict in ('Сильный', 'Хороший', 'Урок ок'): verdict = 'Доработать'
    p = r['time'] ** (1 / max(1, acts)); c1 = 1 - min(rand / 0.1, 1); c2 = 1 - min(p / 0.8, 1); c3 = min(0.3 / mw, 1) if mw < 9 else 0; c4 = min((need - 1) / 3, 1)
    hard = round(10 * (0.25 * c1 + 0.3 * c2 + 0.25 * c3 + 0.2 * c4), 1)
    ws_all = [w['ws'] for w in r['windows'] if not w['open']]
    out.append(dict(n=m['i'] + 1, id=m['id'], ch=m['ch'], name=m['name'], note=m['note'], hint=m['hint'], role=role, K=K, total=total, flags=flags,
                    verdict=verdict, hard=hard, D=D, need=need, order_m=order_m, time_m=time_m, mech=mech, twin=j['twin'],
                    comment=j['comment'], proposal=j['proposal'], dark=m['dark'], big=m['big'], puppets=m['puppets'],
                    m=dict(rand=rand, randAll=r['randAll'], time=r['time'], order=r['order'], minW=None if mw >= 9 else mw,
                           minWs=min(ws_all) if ws_all else None, acts=acts, gap=gap, T=T, rush=r['rush'], big=r['bigSwipe'],
                           nothing=r['nothing'], spark=None if s is None else round(s, 2), verbs=r['verbs'], ev=r['ev'])))
# the curve: a level far harder or easier than its neighbours in the chapter
for c in range(1, 11):
    ch = [o for o in out if o['ch'] == c]
    for k, o in enumerate(ch):
        nb = [ch[q]['hard'] for q in (k - 2, k - 1, k + 1, k + 2) if 0 <= q < len(ch)]
        d = o['hard'] - st.mean(nb)
        o['curve'] = 'всплеск' if d >= 3 else 'провал' if d <= -3 and o['role'] not in ('У', 'П') else ''
json.dump(out, open('scores.json', 'w'), ensure_ascii=False)
# summary
from collections import Counter
print('verdicts', Counter(o['verdict'] for o in out))
print('flags', Counter(f for o in out for f in o['flags']))
for c in range(1, 11):
    ch = [o for o in out if o['ch'] == c]
    print('ch%d avg %d  hard %.1f  K6avg %.2f  %s' % (c, st.mean(o['total'] for o in ch), st.mean(o['hard'] for o in ch), st.mean(o['K']['K6'] for o in ch),
          ' '.join('%s:%d%s' % (o['id'], o['total'], '!' if o['flags'] else '') for o in ch)))
print('curve', [(o['id'], o['curve'], o['hard']) for o in out if o['curve']])
print('K avg', {k: round(st.mean(o['K'][k] for o in out), 2) for k in W})
print('K3 dist', Counter(o['K']['K3'] for o in out), 'K9 dist', Counter(o['K']['K9'] for o in out), 'K7', Counter(o['K']['K7'] for o in out))
last_rel = sum(1 for o in out if 'release-moving' in o['m']['verbs'][-1])
any_rel = sum(1 for o in out if any('release-moving' in v for v in o['m']['verbs']))
print('ends with release-moving', last_rel, 'uses it', any_rel)
print('top', sorted(((o['total'], o['id']) for o in out), reverse=True)[:12])
print('bottom', sorted((o['total'], o['id']) for o in out)[:15])
