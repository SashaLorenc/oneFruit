"""
Test du pipeline de bout en bout avec de faux serveurs Meshy et Roblox (aucune clé, aucun crédit).
Lancer :  python -m unittest discover -s tools/asset-pipeline/tests
"""

import json
import os
import sys
import tempfile
import threading
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import pipeline  # noqa: E402

FAKE_GLB = b"glTF" + b"\x00" * 64


class FakeApis(BaseHTTPRequestHandler):
    tasks: dict = {}
    polls: dict = {}
    uploads: list = []
    seen_auth: list = []

    def log_message(self, *args):
        pass

    def reply(self, code, payload=None, raw=None):
        body = raw if raw is not None else json.dumps(payload).encode()
        self.send_response(code)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"]))
        if self.path == "/openapi/v2/text-to-3d":
            assert self.headers["Authorization"] == "Bearer meshy-test"
            data = json.loads(body)
            task_id = f"task-{len(self.tasks) + 1}"
            self.tasks[task_id] = data
            self.polls[task_id] = 0
            return self.reply(202, {"result": task_id})
        if self.path == "/assets/v1/assets":
            assert self.headers["x-api-key"] == "roblox-test"
            self.uploads.append((self.headers["Content-Type"], body))
            return self.reply(200, {"path": "operations/op-1", "done": False})
        self.reply(404, {"message": "unknown"})

    def do_GET(self):
        self.seen_auth.append((self.path, self.headers.get("Authorization")))
        if self.path.startswith("/openapi/v2/text-to-3d/"):
            task_id = self.path.rsplit("/", 1)[1]
            self.polls[task_id] += 1
            done = self.polls[task_id] >= 2
            base = f"http://127.0.0.1:{self.server.server_port}"
            return self.reply(200, {
                "id": task_id,
                "status": "SUCCEEDED" if done else "IN_PROGRESS",
                "progress": 100 if done else 40,
                "model_urls": {"glb": f"{base}/files/model.glb"} if done else {},
                "thumbnail_url": f"{base}/files/thumb.png",
                "consumed_credits": 20,
            })
        if self.path.startswith("/openapi/v2/text-to-3d"):
            return self.reply(200, [])
        if self.path == "/files/model.glb":
            return self.reply(200, raw=FAKE_GLB)
        if self.path == "/files/thumb.png":
            return self.reply(200, raw=b"png")
        if self.path == "/assets/v1/operations/op-1":
            return self.reply(200, {"path": "operations/op-1", "done": True, "response": {
                "assetId": "987654321", "moderationResult": {"moderationState": "Approved"}}})
        self.reply(404, {"message": "unknown"})


class PipelineTest(unittest.TestCase):
    def setUp(self):
        self.server = ThreadingHTTPServer(("127.0.0.1", 0), FakeApis)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        FakeApis.tasks, FakeApis.polls, FakeApis.uploads, FakeApis.seen_auth = {}, {}, [], []
        self.tmp = Path(tempfile.mkdtemp())
        (self.tmp / "assets.json").write_text((HERE.parent / "assets.json").read_text(encoding="utf-8"), encoding="utf-8")
        pipeline.HERE = self.tmp
        pipeline.CATALOG_FILE = self.tmp / "assets.json"
        pipeline.LOCK_FILE = self.tmp / "assets.lock.json"
        pipeline.ENV_FILE = self.tmp / ".env"
        pipeline.OUTPUT_DIR = self.tmp / "output"
        pipeline.LUAU_IDS_FILE = self.tmp / "AssetIds.luau"
        pipeline.REPO = self.tmp
        pipeline.POLL_SECONDS = 0.01
        os.environ["NO_PROXY"] = os.environ["no_proxy"] = "127.0.0.1,localhost"
        base = f"http://127.0.0.1:{self.server.server_port}"
        pipeline.ENV_FILE.write_text(
            f"MESHY_API_KEY=meshy-test\nROBLOX_API_KEY=roblox-test\nROBLOX_CREATOR_ID=123\n"
            f"MESHY_BASE_URL={base}\nROBLOX_BASE_URL={base}\nBLENDER_PATH={self.tmp / 'no-blender'}\n",
            encoding="utf-8")

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()

    def test_make_end_to_end(self):
        self.assertEqual(pipeline.main(["make", "Cutlass", "--yes"]), 0)

        preview, refine = FakeApis.tasks["task-1"], FakeApis.tasks["task-2"]
        self.assertEqual(preview["mode"], "preview")
        self.assertEqual(preview["target_polycount"], 4000)
        self.assertEqual(refine, {**refine, "mode": "refine", "preview_task_id": "task-1"})

        # La clé Meshy n'est jamais envoyée au serveur de fichiers
        for path, auth in FakeApis.seen_auth:
            if path.startswith("/files/"):
                self.assertIsNone(auth)

        ctype, body = FakeApis.uploads[0]
        self.assertTrue(ctype.startswith("multipart/form-data; boundary="))
        self.assertIn(b'name="fileContent"; filename="Cutlass.glb"', body)
        self.assertIn(b"Content-Type: model/gltf-binary", body)
        self.assertIn(FAKE_GLB, body)
        self.assertIn(b'"creator": {"userId": "123"}', body)

        lock = json.loads(pipeline.LOCK_FILE.read_text(encoding="utf-8"))
        self.assertEqual(lock["Cutlass"]["robloxAssetId"], 987654321)
        luau = pipeline.LUAU_IDS_FILE.read_text(encoding="utf-8")
        self.assertIn('["Cutlass"] = {', luau)
        self.assertIn("AssetId = 987654321,", luau)
        self.assertIn("Length = 4.6,", luau)

    def test_rerun_spends_nothing(self):
        pipeline.main(["make", "Cutlass", "--yes"])
        before = len(FakeApis.tasks), len(FakeApis.uploads)
        self.assertEqual(pipeline.main(["make", "Cutlass", "--yes"]), 0)
        self.assertEqual((len(FakeApis.tasks), len(FakeApis.uploads)), before)

    def test_missing_key_is_explained(self):
        pipeline.ENV_FILE.write_text("ROBLOX_API_KEY=x\n", encoding="utf-8")
        os.environ.pop("MESHY_API_KEY", None)
        self.assertEqual(pipeline.main(["generate", "Cutlass", "--yes"]), 1)
        self.assertEqual(FakeApis.tasks, {})

    def test_certificate_error_stops_and_explains(self):
        import ssl
        import urllib.error
        calls = []

        def broken(*args, **kwargs):
            calls.append(1)
            err = ssl.SSLCertVerificationError(1, "certificate verify failed")
            err.verify_message = "certificate has expired"
            raise urllib.error.URLError(err)

        original = pipeline.urllib.request.urlopen
        pipeline.urllib.request.urlopen = broken
        try:
            with self.assertRaises(pipeline.PipelineError) as ctx:
                pipeline.http("GET", "https://api.meshy.ai/x")
        finally:
            pipeline.urllib.request.urlopen = original
        self.assertEqual(len(calls), 1)  # pas de nouvel essai inutile
        self.assertIn("certificate has expired", str(ctx.exception))
        self.assertIn("Date et heure", str(ctx.exception))

    def test_group_creator(self):
        env = {"ROBLOX_CREATOR_ID": "55", "ROBLOX_CREATOR_TYPE": "group"}
        self.assertEqual(pipeline.roblox_creator(env), {"groupId": "55"})


if __name__ == "__main__":
    unittest.main()
