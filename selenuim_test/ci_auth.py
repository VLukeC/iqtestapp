"""Loopback Supabase Auth fixture for the Selenium pipeline."""

import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer


TEST_EMAIL = "jenkins@example.com"
TEST_PASSWORD = "jenkins-fixture-password"
TEST_USER = {
    "id": "00000000-0000-4000-8000-000000000001",
    "aud": "authenticated",
    "role": "authenticated",
    "email": TEST_EMAIL,
    "app_metadata": {},
    "user_metadata": {},
    "created_at": "2026-01-01T00:00:00Z",
}


class AuthHandler(BaseHTTPRequestHandler):
    def respond(self, status, payload=None):
        body = b"" if payload is None else json.dumps(payload).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Access-Control-Allow-Origin", "http://127.0.0.1:15173")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header(
            "Access-Control-Allow-Headers",
            self.headers.get("Access-Control-Request-Headers", "content-type"),
        )
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self):
        self.respond(204)

    def do_GET(self):
        if self.path == "/health":
            self.respond(200, {"status": "ready"})
        else:
            self.respond(404)

    def do_POST(self):
        if self.path != "/auth/v1/token?grant_type=password":
            self.respond(404)
            return

        fields = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if not fields.get("email"):
            self.respond(400, {"code": "validation_failed", "message": "Missing email or phone"})
        elif fields["email"] == TEST_EMAIL and fields.get("password") == TEST_PASSWORD:
            self.respond(200, {
                "access_token": "fixture-access-token",
                "refresh_token": "fixture-refresh-token",
                "token_type": "bearer",
                "expires_in": 3600,
                "user": TEST_USER,
            })
        else:
            self.respond(400, {"code": "invalid_credentials", "message": "Invalid login credentials"})


if __name__ == "__main__":
    with ThreadingHTTPServer(("127.0.0.1", 15421), AuthHandler) as server:
        server.serve_forever()
