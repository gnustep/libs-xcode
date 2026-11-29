"""Exercise release tags in disposable repos and publishing with a fake gh."""

import json
import os
import shutil
from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[2]
TAG = 'XCode-0_6_0'


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.repo = self.root / 'repo'
        self.repo.mkdir()
        self.output = self.root / 'release assets'
        self.git('init', '-q')
        self.git('config', 'user.name', 'Release Test')
        self.git('config', 'user.email', 'test@example.invalid')
        (self.repo / 'Version').write_text('VERSION_NUMBER=0.6.0\nVERSION=${VERSION_NUMBER}\n')
        (self.repo / 'GNUmakefile').write_text('include Version\n')
        (self.repo / 'source.txt').write_text('committed source\n')
        self.git('add', '.')
        self.git('commit', '-qm', 'Fixture')
        self.git('tag', '-a', TAG, '-m', 'Release')

    def git(self, *args):
        return subprocess.check_output(['git', *args], cwd=self.repo)



class ReleaseCommandTests(unittest.TestCase):
    setUp = ReleaseTests.setUp
    git = ReleaseTests.git

    def prepare(self):
        self.git('tag', '-d', TAG)
        scripts = self.repo / 'Scripts'
        scripts.mkdir()
        shutil.copy2(ROOT / 'Scripts/release.sh', scripts / 'release.sh')
        self.git('add', '.')
        self.git('commit', '-qm', 'Release command')
        self.remote = self.root / 'remote.git'
        subprocess.run(['git', 'init', '--bare', '-q', str(self.remote)], check=True)
        self.git('remote', 'add', 'origin', str(self.remote))

    def run_release(self, *args, env=None):
        # Invoke outside the checkout to verify script-relative path handling.
        return subprocess.run(
            [str(self.repo / 'Scripts/release.sh'), *args], cwd=self.root,
            env=env, capture_output=True, text=True)

    def test_pushes_only_annotated_version_tag_and_can_retry(self):
        self.prepare()
        for attempt in range(2):
            result = self.run_release()
            self.assertEqual(result.returncode, 0, result.stderr)
        refs = subprocess.check_output(
            ['git', '--git-dir=' + str(self.remote), 'for-each-ref',
             '--format=%(refname)']).decode().splitlines()
        self.assertEqual(refs, ['refs/tags/' + TAG])
        self.assertEqual(self.git('cat-file', '-t', TAG).strip(), b'tag')
        self.assertEqual(self.git('rev-parse', TAG + '^{commit}'),
                         self.git('rev-parse', 'HEAD'))

    def test_dry_run_creates_no_tag(self):
        self.prepare()
        result = self.run_release('--dry-run')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('Would tag commit', result.stdout)
        self.assertEqual(self.git('tag', '--list'), b'')

    def test_dirty_tree_is_rejected(self):
        self.prepare()
        (self.repo / 'untracked').write_text('unfinished work')
        result = self.run_release()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Commit or stash', result.stderr)
        self.assertEqual(self.git('tag', '--list'), b'')

    def test_conflicting_local_tag_is_rejected(self):
        self.prepare()
        self.git('tag', TAG, 'HEAD^')
        result = self.run_release()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('refusing to move', result.stderr)
        self.assertEqual(self.git('rev-parse', TAG), self.git('rev-parse', 'HEAD^'))

    def test_conflicting_remote_tag_is_not_replaced(self):
        self.prepare()
        self.git('tag', TAG, 'HEAD^')
        self.git('push', '-q', 'origin', 'refs/tags/' + TAG)
        old = self.git('rev-parse', TAG)
        self.git('tag', '-d', TAG)
        result = self.run_release()
        self.assertNotEqual(result.returncode, 0)
        actual = subprocess.check_output(
            ['git', '--git-dir=' + str(self.remote), 'rev-parse', TAG])
        self.assertEqual(actual, old)

    def test_custom_remote(self):
        self.prepare()
        self.git('remote', 'rename', 'origin', 'release-target')
        result = self.run_release('--remote', 'release-target')
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_invalid_arguments_and_missing_remote(self):
        self.prepare()
        for args in (('--bad',), ('--remote',), ('--remote', 'missing')):
            with self.subTest(args=args):
                self.assertNotEqual(self.run_release(*args).returncode, 0)
                self.assertEqual(self.git('tag', '--list'), b'')

    def test_invalid_version_is_rejected(self):
        self.prepare()
        (self.repo / 'Version').write_text('MAJOR_VERSION=bad\n')
        self.git('commit', '-qam', 'Invalid version')
        result = self.run_release()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('Missing or invalid', result.stderr)
        self.assertEqual(self.git('tag', '--list'), b'')

    def test_version_bump_only_needs_version_file(self):
        self.prepare()
        (self.repo / 'Version').write_text(
            'VERSION_NUMBER=0.7.0\nVERSION=${VERSION_NUMBER}\n')
        self.git('commit', '-qam', 'Bump version')
        result = self.run_release('--dry-run')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('XCode-0_7_0', result.stdout)
        self.assertEqual(self.git('tag', '--list'), b'')

    def fake_publish(self, ready, *args):
        self.prepare()
        self.git('tag', TAG)
        self.git('remote', 'set-url', 'origin', 'git@github.com:gnustep/libs-xcode.git')
        fake = self.root / 'gh'
        fake.write_text('''#!/usr/bin/env python3
import json, os, sys
with open(os.environ['GH_CALLS'], 'a') as log:
    log.write(json.dumps(sys.argv[1:]) + '\\n')
if sys.argv[2] == 'view':
    print(os.environ['DRAFT_READY'])
''')
        fake.chmod(0o755)
        log = self.root / 'gh-calls'
        result = self.run_release('--publish', *args, env={
            **os.environ, 'PATH': str(self.root) + os.pathsep + os.environ['PATH'],
            'GH_CALLS': str(log), 'DRAFT_READY': ready})
        calls = [json.loads(line) for line in log.read_text().splitlines()]
        return result, calls

    def test_publish_completed_draft(self):
        result, calls = self.fake_publish('true')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls[1], ['release', 'edit', TAG, '--repo',
                                  'github.com/gnustep/libs-xcode', '--draft=false'])
        self.assertIn('libs-xcode-0.6.0.tar.gz.sha256', calls[0][-1])

    def test_publish_dry_run_does_not_edit(self):
        result, calls = self.fake_publish('true', '--dry-run')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('Would publish', result.stdout)
        self.assertEqual(len(calls), 1)

    def test_incomplete_or_published_release_is_rejected(self):
        result, calls = self.fake_publish('false')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('completed source assets', result.stderr)
        self.assertEqual(len(calls), 1)


if __name__ == '__main__':
    unittest.main()
