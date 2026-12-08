"""Exercise deployment success and rollback using a local Docker command substitute.

These tests do not build an image, connect to EC2, or call AWS.
"""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

PROJECT = Path(__file__).resolve().parents[1]
REVISION = "a" * 40
IMAGE = "ghcr.io/student/app@sha256:" + "b" * 64

MOCK_SUDO = r'''#!/usr/bin/env python3
import json, os, sys
from pathlib import Path
p = Path(os.environ['DEPLOY_TEST_STATE'])
s = json.loads(p.read_text())
args = sys.argv[1:]
if args[0] == '-n': args.pop(0)
if args[0] == 'cloud-init': sys.exit(0)
assert args.pop(0) == 'docker', args
if args[0] == '--config': args = args[2:]
s['calls'].append(args)
cmd = args[0]
result = 0
if cmd == 'login':
    assert sys.stdin.read().strip() == 'test-ephemeral-token'
elif cmd == 'pull':
    if s['mode'] == 'pull-failure': result = 11
elif cmd == 'container' and args[1] == 'inspect':
    result = 0 if args[2] in s['containers'] else 1
elif cmd == 'rename':
    s['containers'][args[2]] = s['containers'].pop(args[1])
elif cmd == 'stop':
    s['containers'][args[-1]]['running'] = False
elif cmd == 'run':
    s['containers']['practice12'] = {'revision': os.environ['DEPLOY_TEST_REVISION'], 'running': True}
    if s['mode'] == 'start-failure': result = 12
elif cmd == 'inspect':
    print('unhealthy' if s['mode'] == 'unhealthy' else 'healthy')
elif cmd == 'exec':
    print('wrong' if s['mode'] == 'wrong-revision' else s['containers']['practice12']['revision'])
elif cmd == 'rm':
    s['containers'].pop(args[-1], None)
elif cmd == 'start':
    s['containers'][args[1]]['running'] = True
elif cmd not in ('info', 'logs'):
    raise AssertionError(args)
p.write_text(json.dumps(s))
sys.exit(result)
'''


class DeploymentTests(unittest.TestCase):
    def run_deploy(self, mode="healthy", existing=True):
        with tempfile.TemporaryDirectory() as folder:
            folder = Path(folder)
            command = folder / "sudo"
            command.write_text(MOCK_SUDO)
            command.chmod(0o755)
            state = folder / "state.json"
            state.write_text(json.dumps({
                "mode": mode,
                "containers": {"practice12": {"revision": "old", "running": True}} if existing else {},
                "calls": [],
            }))
            env = {
                **os.environ,
                "PATH": str(folder) + os.pathsep + os.environ["PATH"],
                "DEPLOY_TEST_STATE": str(state),
                "DEPLOY_TEST_REVISION": REVISION,
            }
            result = subprocess.run(
                ["bash", str(PROJECT / "scripts/deploy.sh"), IMAGE, "student", REVISION],
                input="test-ephemeral-token\n", capture_output=True, text=True,
                env=env, timeout=20,
            )
            self.assertNotIn("test-ephemeral-token", result.stdout + result.stderr)
            return result, json.loads(state.read_text())

    def test_first_deployment(self):
        result, state = self.run_deploy(existing=False)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(state["containers"], {"practice12": {"revision": REVISION, "running": True}})

    def test_success_replaces_previous_version(self):
        result, state = self.run_deploy()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(state["containers"], {"practice12": {"revision": REVISION, "running": True}})

    def test_failed_pull_leaves_current_service_running(self):
        result, state = self.run_deploy("pull-failure")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(state["containers"], {"practice12": {"revision": "old", "running": True}})
        self.assertFalse(any(c[0] in ("stop", "rename", "rm", "run") for c in state["calls"]))

    def test_unhealthy_image_restores_previous_container(self):
        result, state = self.run_deploy("unhealthy")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(state["containers"], {"practice12": {"revision": "old", "running": True}})

    def test_wrong_revision_restores_previous_container(self):
        result, state = self.run_deploy("wrong-revision")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(state["containers"], {"practice12": {"revision": "old", "running": True}})

    def test_failed_container_start_restores_previous_container(self):
        result, state = self.run_deploy("start-failure")
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(state["containers"], {"practice12": {"revision": "old", "running": True}})

    def test_first_deployment_failure_removes_broken_container(self):
        result, state = self.run_deploy("unhealthy", existing=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(state["containers"], {})


if __name__ == "__main__":
    unittest.main()
