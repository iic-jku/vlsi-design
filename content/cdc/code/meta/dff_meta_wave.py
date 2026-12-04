# SPDX-FileCopyrightText: 2026 Simon Dorrer
# SPDX-License-Identifier: Apache-2.0
# Description: Waveforms of a metastable sg13cmos5l_dfrbpq_1 in the
# typical corner, with 1.5 fF at each internal node. Finds the critical
# data edge as dff_meta.py does, runs the transient with the rising D
# delta before and after it, and writes CLK, D, the master latch node
# net4, which follows D while the master is open, and Q, from the clock
# edge on a 5 ps grid, to meta_wave.csv. Prints where the two nodes of
# the master latch wait, the metastable point, and when each run leaves
# it.
# Usage: python3 dff_meta_wave.py

import csv
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np

import dff_meta as m

DELTAS = (1e-11, 1e-13, 1e-15, 1e-17)   # s, on both sides
GRID = np.arange(-300, 1901, 5)         # ps from the clock edge
SAVE = ('v(clk)', 'v(d)', 'v(x1.net4)', 'v(x1.net6)', 'v(q)')
CTRL = ('.control\nset wr_singlescale\nrun\nwrdata wave.txt '
        + ' '.join(SAVE) + '\n.endc\n')


def wave(td, setup, work):
    """The SAVE nodes on GRID, for a data edge at td."""
    (work / 'wave.cir').write_text(
        m.deck(td, setup).replace('.end\n', CTRL + '.end\n'),
        encoding='utf-8')
    out = subprocess.run(['ngspice', '-b', 'wave.cir'], cwd=work,
                         capture_output=True, text=True).stdout
    if not (work / 'wave.txt').exists():
        sys.exit('ngspice failed:\n' + out[-2000:])
    data = np.loadtxt(work / 'wave.txt')
    (work / 'wave.txt').unlink()
    # The clock ramp is linear, so it crosses VDD/2 halfway
    t = (data[:, 0] - m.T_CLK - 0.075e-9) * 1e12
    return [np.interp(GRID, t, data[:, i + 1])
            for i in range(len(SAVE))]


def cross(t, v, level, rising, since):
    """First time from since on where v crosses level, or None."""
    on = t >= since
    t, v = t[on], v[on]
    past = v > level if rising else v < level
    i = int(np.argmax(past))
    if i == 0:
        return None
    return t[i - 1] + (level - v[i - 1]) / (v[i] - v[i - 1]) * 5


def ps(t):
    return f'{t:9.1f}' if t is not None else '        -'


def main():
    mos, vdd, temp = m.CORNERS['typ']
    setup = (mos, vdd, temp, m.cell(1.5))
    work = Path(tempfile.mkdtemp(prefix='dff_meta_wave_'))
    lo = m.critical(setup, work)
    print(f'critical data edge: D crosses VDD/2 '
          f'{(m.T_CLK - lo) * 1e12:.1f} ps before CLK')
    runs = {'normal': lo - 1e-9}   # data 1 ns early
    for d in DELTAS:
        runs[f'early_{d:.0e}'] = lo - d
        runs[f'late_{d:.0e}'] = lo + d
    res = {name: wave(td, setup, work) for name, td in runs.items()}
    shutil.rmtree(work)
    last = f'early_{DELTAS[-1]:.0e}'
    cols = {'t_ps': GRID, 'clk': res['normal'][0], 'd': res[last][1]}
    for name, (_, _, net4, _, q) in res.items():
        cols[f'net4_{name}'] = net4
        cols[f'q_{name}'] = q
    with open('meta_wave.csv', 'w', encoding='utf-8', newline='') as f:
        w = csv.writer(f, lineterminator='\n')
        w.writerow(cols)
        for row in zip(*cols.values()):
            w.writerow([int(row[0])]
                       + [f'{round(x, 3) + 0.0:.3f}' for x in row[1:]])
    # The run nearest the critical point waits longest at the
    # metastable point, where net4 changes least
    _, _, net4, net6, q = res[last]
    on = (GRID > 100) & (GRID < 900)
    i = np.argmin(np.abs(np.gradient(net4))[on])
    vm = net4[on][i]
    print(f'metastable point: net4 = {vm:.3f} V, net6 = '
          f'{net6[on][i]:.3f} V, Q = {round(q[on][i], 3) + 0.0:.3f} V '
          f'at {GRID[on][i]} ps')
    # A run leaves the point when net4 is halfway to the rail it ends at
    print('  run             net4 leaves it (ps)   Q at VDD/2 (ps)')
    for name, (_, _, net4, _, q) in res.items():
        late = name.startswith('late')
        near = np.nonzero((GRID >= 0) & (np.abs(net4 - vm) < 0.1))[0]
        t4 = None
        if len(near):
            t4 = cross(GRID, net4, vm / 2 if late else (vm + vdd) / 2,
                       not late, GRID[near[0]])
        tq = cross(GRID, q, vdd / 2, True, 0)
        print(f'  {name:15s} {ps(t4)}             {ps(tq)}')
    print('wrote meta_wave.csv')


if __name__ == '__main__':
    main()
