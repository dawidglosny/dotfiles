"""A fake Redmine REST API for tests/redmine.sh: GET /issues/1234.json and PUT (saves the body to argv[2])."""
import json, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
KEY = "test-key-123"
ISSUE = {"issue": {"id": 1234, "project": {"id": 1, "name": "Shop"}, "tracker": {"id": 2, "name": "Feature"},
  "status": {"id": 1, "name": "New"}, "priority": {"id": 2, "name": "Normal"}, "author": {"id": 5, "name": "Anna Nowak"},
  "subject": "Dodać \"eksport\" zamówień do CSV", "description": "Klient chce eksport.\nKolumny: id, data, kwota.",
  "created_on": "2026-12-20T10:00:00Z", "attachments": [{"id": 9, "filename": "mockup.png", "content_url": "http://127.0.0.1:8765/attachments/download/9/mockup.png"}],
  "journals": [
    {"id": 1, "user": {"id": 5, "name": "Anna Nowak"}, "notes": "Separator: średnik", "created_on": "2026-12-21T09:00:00Z", "private_notes": False, "details": []},
    {"id": 2, "user": {"id": 6, "name": "Jan Kowalski"}, "notes": "", "created_on": "2026-12-21T09:05:00Z", "private_notes": False, "details": [{"property": "attr", "name": "status_id", "old_value": "1", "new_value": "2"}]},
    {"id": 3, "user": {"id": 6, "name": "Jan Kowalski"}, "notes": "Tajne: budżet 5k", "created_on": "2026-12-21T09:10:00Z", "private_notes": True, "details": []}]}}
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def ok(self):
        if self.headers.get("X-Redmine-API-Key") != KEY:
            self.send_response(401); self.end_headers(); return False
        return True
    def do_GET(self):
        if not self.ok(): return
        if self.path.startswith("/issues/1234.json"):
            body = json.dumps(ISSUE).encode(); self.send_response(200)
            self.send_header("Content-Type", "application/json"); self.end_headers(); self.wfile.write(body)
        else:
            self.send_response(404); self.end_headers()
    def do_PUT(self):
        if not self.ok(): return
        data = self.rfile.read(int(self.headers["Content-Length"]))
        open(sys.argv[2], "wb").write(data)
        self.send_response(204); self.end_headers()
HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
