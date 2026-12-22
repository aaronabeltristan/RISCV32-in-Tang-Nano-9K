# tr_parse.py: summarise a Gowin timing report (rv32_tr_content.html)
# usage: python tr_parse.py <tr_content.html> [label]   (prints JSON-ish summary)
import re, html, sys, json
def load(p):
    t = open(p, encoding='utf-8', errors='replace').read()
    s = html.unescape(re.sub(r'<[^>]+>', '\n', t))
    return [l.strip() for l in s.split('\n') if l.strip()]
def parse(p):
    L = load(p); R = {}
    i = L.index('Actual Fmax'); R['fmax'] = float(L[i+6].split('(')[0])
    R['ll_fmax'] = int(L[i+7])
    h = L.index('Hold Paths Table'); R['hold'] = float(L[h+12])
    paths = []
    idx = [k for k, x in enumerate(L) if re.fullmatch(r'Path\d+', x)]
    idx.append(len(L))
    for a, b in zip(idx, idx[1:]):
        blk = L[a:b]
        if 'Hold' in ' '.join(blk[:3]): pass
        d = {'n': int(blk[0][4:])}
        d['slack'] = float(blk[blk.index('Slack')+1])
        d['from'] = blk[blk.index('From')+1]; d['to'] = blk[blk.index('To')+1]
        ll = blk.index('Logic Level'); d['ll'] = int(blk[ll+1])
        ad = blk.index('Arrival Data Path Delay')
        m = re.findall(r'(cell|route|tC2Q): ([\d.]+)', blk[ad+1]); dd = {k: float(v) for k, v in m}
        d['cell'], d['route'] = dd['cell'], dd['route'] + dd.get('tC2Q', 0)
        d['data_delay'] = round(dd['cell'] + dd['route'] + dd.get('tC2Q', 0), 3)
        s0 = blk.index('Data Arrival Path:'); s1 = blk.index('Data Required Path:')
        rows = blk[s0+8:s1]
        d['nodes'] = [x for x in rows if x.startswith('u_')]
        d['arrival'] = rows
        paths.append(d)
        if len(paths) == 25: break       # setup paths come first
    R['paths'] = paths
    return R
def cluster(d):
    f, t, ns = d['from'], d['to'], ' '.join(d['nodes'])
    if '/u_divider/' in t: return 'MDU divider'
    if '/u_mdu/' in t and re.search(r'/(mag[12]_q|neg_q|rem_q)', t): return 'MDU setup mag*_q/neg_q'
    if '/mem_mdu_res' in t: return 'MDU multiply (EX)'
    if '/u_pr_id_ex/' in t: return 'ID decode/operands'
    if re.search(r'u_pc/|pc_current|u_imem|instruction_|u_pr_if_id|if_', t): return 'IF/PC/fetch'
    if '/u_alu/' in ns: return 'EX ALU'
    if re.search(r'u_result_mux|u_dmem|wb_result', ns): return 'MEM data'
    return 'Other'
if __name__ == '__main__':
    R = parse(sys.argv[1])
    print(f"Fmax {R['fmax']} MHz  LL {R['ll_fmax']}  hold {R['hold']}")
    for d in R['paths']:
        print(f"{d['n']:2} {d['slack']:6.3f} LL{d['ll']} DD {d['data_delay']:6.3f} cell {d['cell']:.3f} route {d['route']:.3f} [{cluster(d)}] {d['from']} -> {d['to']}")
