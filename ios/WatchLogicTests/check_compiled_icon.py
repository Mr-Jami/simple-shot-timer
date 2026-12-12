#!/usr/bin/env python3
"""Check the assigned watch launcher icon, not merely Assets.car existence.

Usage: python3 ios/WatchLogicTests/check_compiled_icon.py path/to/ShotTimerWatch.app
Requires Xcode's watchOS assetutil. Does not install or modify the app.
"""
import json
from pathlib import Path
import plistlib
import subprocess
import sys


def validate(info, assets):
    assert info['UIDeviceFamily'] == [4], 'Not a watch application'
    name = info['CFBundleIcons']['CFBundlePrimaryIcon']['CFBundleIconName']
    icons = [a for a in assets if a.get('Name') == name
             and a.get('Idiom') == 'watch' and a.get('AssetType') == 'Icon Image']
    assert icons, f'Assigned icon {name!r} has no compiled watch icon rendition'
    assert any(a.get('Opaque') and a.get('PixelWidth') == 1024
               and a.get('PixelHeight') == 1024 for a in icons), 'Missing opaque 1024 watch icon'
    assert any(a.get('Name') == name and a.get('Idiom') == 'watch'
               and a.get('AssetType') == 'MultiSized Image' for a in assets), 'Missing watch icon index'



if __name__ == '__main__':
    app = Path(sys.argv[1])
    with (app / 'Info.plist').open('rb') as stream:
        info = plistlib.load(stream)
    assets = json.loads(subprocess.check_output(
        ['xcrun', '--sdk', 'watchos', 'assetutil', '--info', str(app / 'Assets.car')]))
    # Prove a populated catalog with a mismatched assigned icon cannot pass.
    wrong = dict(info, CFBundleIcons={'CFBundlePrimaryIcon': {'CFBundleIconName': '__missing__'}})
    try:
        validate(wrong, assets)
    except AssertionError:
        pass
    else:
        raise AssertionError('Negative control accepted an unassigned icon')
    validate(info, assets)
    print(f'PASS: {app}: assigned opaque watch AppIcon and multisize index; negative control rejected')
