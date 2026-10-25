import contextlib
import io
import json
import threading
import unittest
from http.server import BaseHTTPRequestHandler, HTTPServer

from check_gateway import check


class GatewayCheckTest(unittest.TestCase):
    def setUp(self):
        self.health = {"status": "ok"}
        self.whoami_status = 200
        self.whoami = {"client": "fixture"}
        self.requests = []
        fixture = self

        class Handler(BaseHTTPRequestHandler):
            def do_GET(self):
                fixture.requests.append(self.path)
                self.send_response(200 if self.path == "/healthz" else fixture.whoami_status)
                self.end_headers()
                self.wfile.write(
                    json.dumps(
                        fixture.health if self.path == "/healthz" else fixture.whoami
                    ).encode()
                )

            def log_message(self, *args):
                pass

        self.server = HTTPServer(("127.0.0.1", 0), Handler)
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.addCleanup(self.stop)

    def stop(self):
        self.server.shutdown()
        self.thread.join()
        self.server.server_close()

    def run_check(self):
        with contextlib.redirect_stderr(io.StringIO()):
            return check("http://127.0.0.1:" + str(self.server.server_port), wait_s=0)

    def test_real_health_and_app_connection_both_required(self):
        self.assertEqual(self.run_check(), 0)
        self.assertEqual(self.requests, ["/healthz", "/v1/whoami"])

    def test_success_status_with_unhealthy_body_is_rejected(self):
        self.health = {"status": "error"}
        self.assertEqual(self.run_check(), 1)

    def test_healthy_but_unauthorized_app_is_rejected(self):
        self.whoami_status = 401
        self.assertEqual(self.run_check(), 1)

    def test_wrong_connection_protocol_is_rejected(self):
        self.whoami = {"status": "ok"}
        self.assertEqual(self.run_check(), 1)


if __name__ == "__main__":
    unittest.main()
