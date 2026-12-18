#!/usr/bin/env python3
"""Build and load external examples from a staged, installed SDK only."""
import os
from pathlib import Path
import shutil
import re
import subprocess
import tempfile


APP = Path(__file__).resolve().parents[1]


def main():
    environment = os.environ.copy()
    for key in ('MAKEFLAGS', 'MFLAGS', 'MAKELEVEL'):
        environment.pop(key, None)
    with tempfile.TemporaryDirectory(prefix='ycode-sdk-') as temporary:
        root = Path(temporary)
        stage = root / 'stage'
        install = ['make', '-C', str(APP / 'SDK'),
                   'GNUSTEP_INSTALLATION_DOMAIN=LOCAL', 'DESTDIR=' + str(stage),
                   'GNUSTEP_LOCAL_HEADERS=/sdk/include',
                   'GNUSTEP_LOCAL_LIBRARY=/sdk/lib',
                   'GNUSTEP_LOCAL_DOC=/sdk/doc']
        subprocess.run(install + ['install'], env=environment, check=True)
        sdk = stage / 'sdk/lib/Ycode/SDK'
        headers = stage / 'sdk/include'
        expected = set((sdk / 'public-headers.list').read_text().split())
        assert {p.name for p in (headers / 'Ycode').iterdir()} == expected
        assert (stage / 'sdk/doc/Ycode/SDK/API/YcodePluginSDK.html').is_file()
        docs = stage / 'sdk/doc/Ycode/SDK'
        assert (docs / 'API/default-styles.css').is_file()
        for guide in docs.glob('*.md'):
            for link in re.findall(r'\]\(([^)]+)\)', guide.read_text()):
                if '://' not in link:
                    assert (guide.parent / link.split('#')[0]).exists(), (guide, link)

        workspace = root / 'external'
        shutil.copytree(sdk / 'Examples', workspace)
        for example in ('Language', 'Editor', 'Debugger'):
            subprocess.run(['make', '-C', str(workspace / example),
                            'YCODE_SDK=' + str(sdk),
                            'YCODE_SDK_HEADERS=' + str(headers)],
                           env=environment, check=True)
        libraries = str(APP.parent.parent / 'XCode/XCode.framework/Versions/0')
        environment['LD_LIBRARY_PATH'] = libraries + os.pathsep + environment.get('LD_LIBRARY_PATH', '')
        subprocess.run([str(APP / 'Tests/obj/ycode_tests'), '--check-plugin-sdk',
                        str(workspace)], cwd=APP / 'Tests', env=environment, check=True)
        subprocess.run(install + ['uninstall'], env=environment, check=True)
        assert not sdk.exists()
        assert not (headers / 'Ycode').exists()
        assert not (stage / 'sdk/doc/Ycode/SDK').exists()
    print('Installed SDK build, load, and uninstall checks passed.')


if __name__ == '__main__':
    main()
