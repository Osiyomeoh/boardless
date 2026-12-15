"""Tests for container/boardless-sheet, the run sheet's server. They run inside the boardless image, with a stub
in place of `boardless-inside run` (tests/fixtures/stub-run.sh), so they need Docker but not the SDP:

    tests/sheet-tests.sh
"""
import http.client
import importlib.util
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from importlib.machinery import SourceFileLoader

HERE = os.path.dirname(os.path.abspath(__file__))
SERVER = os.path.join(os.path.dirname(HERE), "container", "boardless-sheet")
STUB = os.path.join(HERE, "fixtures", "stub-run.sh")
EXPLAIN = os.path.join(os.path.dirname(HERE), "container", "boardless-explain")
KEY = "k3y" * 11


def load_sheet():
    loader = SourceFileLoader("boardless_sheet", SERVER)
    spec = importlib.util.spec_from_loader("boardless_sheet", loader)
    mod = importlib.util.module_from_spec(spec)
    loader.exec_module(mod)
    return mod


def free_port():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    port = s.getsockname()[1]
    s.close()
    return port


class TraceTest(unittest.TestCase):
    """The parser reads the messages cmd_run in container/boardless-inside prints."""

    def setUp(self):
        self.sheet = load_sheet()

    def feed_all(self, lines):
        t = self.sheet.Trace()
        out = []
        for line in lines:
            out += t.feed(self.sheet.clean(line.encode()))
        return out

    def test_a_whole_run(self):
        ev = self.feed_all([
            "\x1b[2m[boardless]\x1b[0m qcc -Vgcc_ntox86_64 examples/power-cut/power-cut.c",
            "\x1b[2m[boardless]\x1b[0m built power-cut for QNX 8.0 x86_64 in 1.4s",
            "\x1b[2m[boardless]\x1b[0m QEMU image ready in 4.1s",
            "\x1b[2m[boardless]\x1b[0m booting QNX 8.0 in QEMU (software emulation; about 20 s on an M1)",
            "power-cut on QNX: supply 2,10,2,10",
            "lowest charge 0%",
            "\x1b[2m[boardless]\x1b[0m power-cut exited with 1 (boot + run 30.2s; console: ~/.boardless/run/console.log)",
        ])
        phases = [(e["phase"], e["state"], e.get("secs")) for e in ev if e["type"] == "phase"]
        self.assertEqual(phases, [("build", "start", None), ("build", "done", 1.4), ("image", "start", None),
                                  ("image", "done", 4.1), ("boot", "start", None), ("boot", "done", 30.2)])
        lines = [(e["stream"], e["text"], e.get("first", False)) for e in ev if e["type"] == "line"]
        self.assertEqual(lines, [("program", "power-cut on QNX: supply 2,10,2,10", True),
                                 ("program", "lowest charge 0%", False)])
        self.assertEqual([e["code"] for e in ev if e["type"] == "phase" and e["state"] == "done"
                          and e["phase"] == "boot"], [1])

    def test_compiler_output_is_not_program_output(self):
        ev = self.feed_all([
            "[boardless] qcc -Vgcc_ntox86_64 bad.c",
            "bad.c:3:1: error: expected ';' before '}' token",
            "\x1b[31m[boardless]\x1b[0m build failed",
        ])
        self.assertEqual([(e["stream"], e["text"]) for e in ev if e["type"] == "line"],
                         [("qcc", "bad.c:3:1: error: expected ';' before '}' token")])
        self.assertIn(("build", "failed"), [(e["phase"], e["state"]) for e in ev if e["type"] == "phase"])

    def test_timeout_marks_the_boot_lane_and_the_console_tail(self):
        ev = self.feed_all([
            "[boardless] booting QNX 8.0 in QEMU (software emulation; about 20 s on an M1)",
            "[boardless] no exit marker within 300s; last console lines:",
            "Starting Networking",
        ])
        self.assertIn(("boot", "timeout"), [(e["phase"], e["state"]) for e in ev if e["type"] == "phase"])
        self.assertEqual([e["stream"] for e in ev if e["type"] == "line"], ["console"])


class ServerTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.src = tempfile.mkdtemp()
        os.makedirs(os.path.join(cls.src, "a"))
        os.makedirs(os.path.join(cls.src, ".hidden"))
        for rel, text in [("a/hello.c", "int main(void) { return 3; }\n"), ("bad.c", "int main(void) {\n"),
                          ("slow.c", "int main(void) { for (;;); }\n"), ("notes.txt", "not C\n"),
                          (".hidden/x.c", "\n")]:
            with open(os.path.join(cls.src, rel), "w") as f:
                f.write(text)
        os.symlink("/etc/passwd", os.path.join(cls.src, "link.c"))
        cls.port = free_port()
        env = dict(os.environ, BOARDLESS_SHEET_TOKEN=KEY, BOARDLESS_SHEET_PORT=str(cls.port),
                   BOARDLESS_SHEET_LISTEN=str(cls.port), BOARDLESS_SHEET_BIND="127.0.0.1",
                   BOARDLESS_SRC=cls.src, BOARDLESS_RUNNER="bash " + STUB, BOARDLESS_SHEET_DIR="demo")
        cls.proc = subprocess.Popen([sys.executable, "-I", SERVER], env=env,
                                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for _ in range(100):
            try:
                socket.create_connection(("127.0.0.1", cls.port), timeout=0.2).close()
                break
            except OSError:
                time.sleep(0.05)

    @classmethod
    def tearDownClass(cls):
        cls.proc.terminate()
        cls.proc.wait(5)
        shutil.rmtree(cls.src)

    def req(self, method, path, body=None, key=KEY, host=None, origin=None, ctype="application/json"):
        c = http.client.HTTPConnection("127.0.0.1", self.port, timeout=20)
        headers = {"Host": host or f"127.0.0.1:{self.port}"}
        if key is not None:
            headers["X-Boardless-Token"] = key
        if origin:
            headers["Origin"] = origin
        data = None
        if body is not None:
            data = json.dumps(body).encode() if not isinstance(body, bytes) else body
            headers["Content-Type"] = ctype
        c.request(method, path, body=data, headers=headers)
        r = c.getresponse()
        raw = r.read()
        c.close()
        return r.status, raw, r

    def run_events(self, body):
        status, raw, _ = self.req("POST", "/api/run", body)
        self.assertEqual(status, 200, raw)
        return [json.loads(x) for x in raw.decode().splitlines()]

    # --- who may call it

    def test_api_needs_the_session_key(self):
        self.assertEqual(self.req("GET", "/api/files", key=None)[0], 401)
        self.assertEqual(self.req("GET", "/api/files", key="wrong")[0], 401)
        self.assertEqual(self.req("GET", "/api/files")[0], 200)

    def test_other_host_names_are_refused_even_with_the_key(self):
        # DNS rebinding: a page on evil.example resolves to 127.0.0.1 but its requests still say Host: evil.example
        self.assertEqual(self.req("GET", "/api/files", host=f"evil.example:{self.port}")[0], 403)
        self.assertEqual(self.req("GET", "/", host=f"evil.example:{self.port}")[0], 403)
        self.assertEqual(self.req("GET", "/api/files", host=f"localhost:{self.port}")[0], 200)

    def test_other_origins_cannot_start_a_run(self):
        status, _, _ = self.req("POST", "/api/run", {"file": "a/hello.c", "args": ""}, origin="https://evil.example")
        self.assertEqual(status, 403)

    def test_run_needs_a_json_body(self):
        status, _, _ = self.req("POST", "/api/run", b"file=a/hello.c", ctype="application/x-www-form-urlencoded")
        self.assertEqual(status, 415)

    def test_page_is_served_with_a_strict_content_policy(self):
        status, raw, r = self.req("GET", "/", key=None)
        self.assertEqual(status, 200)
        self.assertIn(b"<!doctype html>", raw[:40].lower())
        self.assertIn("script-src 'self'", r.getheader("Content-Security-Policy"))
        self.assertIn("frame-ancestors 'none'", r.getheader("Content-Security-Policy"))
        self.assertEqual(self.req("GET", "/sheet.js", key=None)[0], 200)
        self.assertEqual(self.req("GET", "/../boardless-sheet", key=None)[0], 404)

    # --- which files

    def test_lists_c_files_but_not_hidden_folders_or_other_files(self):
        status, raw, _ = self.req("GET", "/api/files")
        body = json.loads(raw)
        self.assertEqual(body["dir"], "demo")
        self.assertEqual(body["files"], ["a/hello.c", "bad.c", "slow.c"])

    def test_source_is_read_only_inside_the_folder(self):
        status, raw, _ = self.req("GET", "/api/source?path=a/hello.c")
        self.assertEqual((status, json.loads(raw)["text"]), (200, "int main(void) { return 3; }\n"))
        for bad in ["../etc/passwd", "/etc/passwd", "notes.txt", "link.c", "a/../../etc/passwd.c", "nothere.c"]:
            self.assertEqual(self.req("GET", "/api/source?path=" + bad)[0], 400, bad)

    def test_run_refuses_files_outside_the_folder(self):
        for bad in ["../x.c", "/etc/passwd", "link.c", "notes.txt", ""]:
            self.assertEqual(self.req("POST", "/api/run", {"file": bad, "args": ""})[0], 400, bad)

    def test_run_refuses_unbalanced_quotes_and_odd_timeouts(self):
        self.assertEqual(self.req("POST", "/api/run", {"file": "a/hello.c", "args": "'open"})[0], 400)
        self.assertEqual(self.req("POST", "/api/run", {"file": "a/hello.c", "args": "", "timeout": 1})[0], 400)
        self.assertEqual(self.req("POST", "/api/run", {"file": "a/hello.c", "args": "", "timeout": "9"})[0], 400)

    # --- runs

    def test_a_run_streams_phases_output_and_the_exit_code(self):
        ev = self.run_events({"file": "a/hello.c", "args": "one 'two words' \"it's\""})
        self.assertEqual(ev[0]["type"], "start")
        self.assertEqual(ev[0]["file"], "a/hello.c")
        program = [e["text"] for e in ev if e["type"] == "line" and e["stream"] == "program"]
        self.assertEqual(program, ["hello from the stub", "args: one| two words| it's|"])
        self.assertEqual(ev[-1]["type"], "end")
        self.assertEqual((ev[-1]["code"], ev[-1]["stopped"]), (3, False))
        self.assertTrue(all("t" in e for e in ev))

    def test_a_build_error_ends_the_run_with_exit_2(self):
        ev = self.run_events({"file": "bad.c", "args": ""})
        self.assertIn(("build", "failed"), [(e["phase"], e["state"]) for e in ev if e["type"] == "phase"])
        self.assertEqual(ev[-1]["code"], 2)

    def test_one_run_at_a_time_and_stop_kills_qemu_too(self):
        got = {}
        t = threading.Thread(target=lambda: got.update(ev=self.run_events({"file": "slow.c", "args": ""})))
        t.start()
        for _ in range(100):
            if subprocess.run(["pgrep", "-x", "sleep"], capture_output=True).returncode == 0:
                break
            time.sleep(0.05)
        self.assertEqual(self.req("POST", "/api/run", {"file": "a/hello.c", "args": ""})[0], 409)
        self.assertEqual(self.req("POST", "/api/stop", {})[0], 200)
        t.join(10)
        self.assertFalse(t.is_alive())
        self.assertTrue(got["ev"][-1]["stopped"])
        time.sleep(0.3)
        # the stub's sleep runs under `timeout`, which moves it to its own process group, as QEMU is in cmd_run
        self.assertNotEqual(subprocess.run(["pgrep", "-x", "sleep"], capture_output=True).returncode, 0)
        self.assertEqual(self.req("POST", "/api/run", {"file": "a/hello.c", "args": ""})[0], 200)

    def test_status_reports_the_target(self):
        status, raw, _ = self.req("GET", "/api/status")
        body = json.loads(raw)
        self.assertEqual(status, 200)
        self.assertIn("sdp", body)
        self.assertTrue(body["qemu"].startswith("QEMU emulator version"))


class ExplainEndpointTest(unittest.TestCase):
    """POST /api/explain runs container/boardless-explain on the last failed run, against the fake Messages API
    from tests/test_explain.py. The tests run in name order: nothing to explain yet, then a failed run."""

    @classmethod
    def setUpClass(cls):
        loader = SourceFileLoader("test_explain", os.path.join(HERE, "test_explain.py"))
        spec = importlib.util.spec_from_loader("test_explain", loader)
        cls.te = importlib.util.module_from_spec(spec)
        loader.exec_module(cls.te)
        cls.fake = cls.te.Fake()
        cls.src = tempfile.mkdtemp()
        with open(os.path.join(cls.src, "hello.c"), "w") as f:
            f.write("int main(void) { return 3; }\n")
        cls.port = free_port()
        env = dict(os.environ, BOARDLESS_SHEET_TOKEN=KEY, BOARDLESS_SHEET_PORT=str(cls.port),
                   BOARDLESS_SHEET_LISTEN=str(cls.port), BOARDLESS_SHEET_BIND="127.0.0.1",
                   BOARDLESS_SRC=cls.src, BOARDLESS_RUNNER="bash " + STUB,
                   BOARDLESS_EXPLAINER=f"{sys.executable} -I {EXPLAIN}", BOARDLESS_EXPLAIN_BASE=cls.fake.base,
                   AWS_BEARER_TOKEN_BEDROCK=cls.te.TOKEN, AWS_REGION="us-east-1")
        cls.proc = subprocess.Popen([sys.executable, "-I", SERVER], env=env,
                                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        for _ in range(100):
            try:
                socket.create_connection(("127.0.0.1", cls.port), timeout=0.2).close()
                break
            except OSError:
                time.sleep(0.05)

    @classmethod
    def tearDownClass(cls):
        cls.proc.terminate()
        cls.proc.wait(5)
        cls.fake.close()
        shutil.rmtree(cls.src)

    req = ServerTest.req

    def test_1_nothing_to_explain_before_a_failed_run(self):
        status, raw, _ = self.req("POST", "/api/explain", {})
        self.assertEqual(status, 400)
        self.assertIn("nothing to explain", json.loads(raw)["error"])
        self.assertEqual(self.fake.requests, [])

    def test_2_explains_the_last_failed_run(self):
        status, raw, _ = self.req("POST", "/api/run", {"file": "hello.c", "args": "one 'two words'"})
        self.assertEqual(status, 200)
        status, raw, _ = self.req("POST", "/api/explain", {})
        self.assertEqual(status, 200, raw)
        self.assertNotIn(self.te.TOKEN.encode(), raw)
        body = json.loads(raw)
        self.assertEqual((body["file"], body["code"]), ("hello.c", 3))
        self.assertTrue(body["text"].startswith("What happened: the battery ran flat"))
        self.assertTrue(any("Amazon Bedrock" in n for n in body["notes"]))
        user = self.fake.requests[-1]["body"]["messages"][0]["content"]
        self.assertIn("   1 | int main(void) { return 3; }", user)
        self.assertIn("hello from the stub", user)
        self.assertIn("args: one| two words|", user)
        self.assertIn("exit code: 3", user)

    def test_3_explain_needs_the_key_and_this_host(self):
        self.assertEqual(self.req("POST", "/api/explain", {}, key=None)[0], 401)
        self.assertEqual(self.req("POST", "/api/explain", {}, origin="https://evil.example")[0], 403)

    def test_4_api_errors_come_back_as_plain_messages(self):
        self.fake.status = 403
        self.fake.reply = {"type": "error", "error": {"type": "permission_error", "message": "no access"}}
        try:
            status, raw, _ = self.req("POST", "/api/explain", {})
        finally:
            self.fake.status, self.fake.reply = 200, self.te.OK_REPLY
        self.assertEqual(status, 502)
        error = json.loads(raw)["error"]
        self.assertIn("rejected the request (403)", error)
        self.assertIn("no access", error)
        self.assertNotIn(self.te.TOKEN.encode(), raw)

    def test_5_explain_checks_claudes_arguments_on_qnx_and_holds_the_run_lock(self):
        self.fake.replies = [self.te.OK_REPLY | {"content": [{"type": "text", "text": "Exit 3 is fixed.\nTRY: fixed"}]}]
        got = {}
        t = threading.Thread(target=lambda: got.update(r=self.req("POST", "/api/explain", {})))
        t.start()
        time.sleep(0.6)  # the stub's `fixed` run takes a second
        busy, raw, _ = self.req("POST", "/api/run", {"file": "hello.c", "args": ""})
        self.assertEqual(busy, 409, raw)
        self.assertIn("checking Claude's suggestion", json.loads(raw)["error"])
        t.join(30)
        status, raw, _ = got["r"]
        self.assertEqual(status, 200, raw)
        text = json.loads(raw)["text"]
        self.assertNotIn("TRY:", text)
        self.assertIn("Checked on QNX: fixed gave exit 0 (try 1 of 3)", text)
        self.assertIn("Confirmed on QNX: -- fixed gives exit 0.", text)
        self.assertEqual(self.req("POST", "/api/run", {"file": "hello.c", "args": "x"})[0], 200)


if __name__ == "__main__":
    unittest.main(verbosity=2)
