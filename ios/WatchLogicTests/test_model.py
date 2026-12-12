#!/usr/bin/env python3
"""Run the production WatchModel on macOS, replacing only watch OS boundaries."""
import os
from pathlib import Path
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
source = (root / 'ShotTimerWatch/ShotTimerWatchApp.swift').read_text()
model = source[source.index('final class WatchModel:'):source.index('struct WatchTimerView:')]
with tempfile.TemporaryDirectory(dir=os.environ['TMPDIR']) as scratch:
    scratch = Path(scratch)
    (scratch / 'model.swift').write_text(
        (root / 'WatchLogicTests/model_stubs.swift').read_text() + '\n' + model)
    (scratch / 'main.swift').write_text((root / 'WatchLogicTests/model_checks.swift').read_text())
    subprocess.run(['swiftc', str(root / 'Shared/WatchLogic.swift'),
                    str(scratch / 'model.swift'), str(scratch / 'main.swift'),
                    '-o', str(scratch / 'checks')], check=True)
    subprocess.run([str(scratch / 'checks')], check=True)
