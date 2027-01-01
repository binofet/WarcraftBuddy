"""Checks of tools/stats_publish.sh with a stand-in for ssh: what is sent, and what is sent again after a failure.
Run: python3 -B dev/test_stats_publish.py"""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

SCRIPT = Path(__file__).resolve().parents[1] / 'tools/stats_publish.sh'


def main():
    tmp = Path(tempfile.mkdtemp()); site, there, bin_ = tmp / 'site', tmp / 'there', tmp / 'bin'
    (site / 'data').mkdir(parents=True); there.mkdir(); bin_.mkdir()
    (bin_ / 'ssh').write_text('#!/bin/bash\n[ -z "$BROKEN" ] || { cat >/dev/null; exit 255; }\nexec bash -c "${@: -1}"\n'); (bin_ / 'ssh').chmod(0o755)

    def send(what='all', to=there, broken=''):
        """Returns the files that arrived, which are taken away again so that the next answer is only the next sending."""
        time.sleep(.02)
        r = subprocess.run(['bash', SCRIPT, site, what], env={**os.environ, 'PATH': f'{bin_}:{os.environ["PATH"]}', 'STATS_DEST': f'host:{to}', 'BROKEN': broken})
        got = sorted(str(f.relative_to(to)) for f in to.rglob('*') if f.is_file())
        for f in got: (to / f).unlink()
        assert (r.returncode != 0) == bool(broken), r.returncode
        time.sleep(.02)
        return got
    for f in ('index.html', 'data/live.json', 'data/big.webp'): (site / f).write_text(f)
    everything = ['data/big.webp', 'data/live.json', 'index.html']
    assert send(broken='1') == [] and send() == everything                        # one that did not arrive is sent again, whole
    assert send() == []
    (site / 'data/live.json').write_text('new'); assert send() == ['data/live.json']
    old = tmp / 'page.js'; old.write_text('x'); os.utime(old, (1, 1)); shutil.copy2(old, site / 'page.js')
    assert send() == ['page.js']                                                  # copied with the old date of its source
    (site / 'index.html').write_text('new'); assert send(broken='1') == [] and send('live') == ['data/live.json'] and send() == ['index.html']
    other = tmp / 'other'; other.mkdir(); assert send(to=other) == sorted(everything + ['page.js'])      # another server has none of it yet
    shutil.rmtree(tmp)
    print('stats_publish: all checks pass')


if __name__ == '__main__':
    main()
