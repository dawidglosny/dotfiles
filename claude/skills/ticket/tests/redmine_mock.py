"""A fake Redmine REST API for tests/redmine.sh: GET /issues/1234.json (?include=allowed_statuses: the workflow's), /issues.json (mine), /issue_statuses.json,
/projects/1/memberships.json, /users/current.json and PUT (saves the body to argv[2]; a status_id changes the status,
except 6, which the "workflow" skips silently like Redmine does; an assigned_to_id must be a member, "" unassigns)."""
import json, re, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
KEY = "test-key-123"
PAGE = 1
ISSUE = {"issue": {"id": 1234, "project": {"id": 1, "name": "Shop"}, "tracker": {"id": 2, "name": "Feature"},
  "status": {"id": 1, "name": "New"}, "assigned_to": {"id": 6, "name": "Jan Kowalski"}, "priority": {"id": 2, "name": "Normal"}, "author": {"id": 5, "name": "Anna Nowak"},
  "subject": "Dodać \"eksport\" zamówień do CSV", "description": "Klient chce eksport.\nKolumny: id, data, kwota.",
  "created_on": "2026-12-20T10:00:00Z", "parent": {"id": 1200},
  "relations": [{"id": 1, "issue_id": 1234, "issue_to_id": 1300, "relation_type": "relates"},
                {"id": 2, "issue_id": 1190, "issue_to_id": 1234, "relation_type": "blocks"}],
  "attachments": [{"id": 9, "filename": "mockup.png", "content_url": "http://127.0.0.1:8765/attachments/download/9/mockup.png"}],
  "journals": [
    {"id": 1, "user": {"id": 5, "name": "Anna Nowak"}, "notes": "Separator: średnik", "created_on": "2026-12-21T09:00:00Z", "private_notes": False, "details": []},
    {"id": 2, "user": {"id": 6, "name": "Jan Kowalski"}, "notes": "", "created_on": "2026-12-21T09:05:00Z", "private_notes": False, "details": [{"property": "attr", "name": "status_id", "old_value": "1", "new_value": "2"}, {"property": "attr", "name": "assigned_to_id", "old_value": "5", "new_value": "6"}]},
    {"id": 3, "user": {"id": 6, "name": "Jan Kowalski"}, "notes": "Tajne: budżet 5k", "created_on": "2026-12-21T09:10:00Z", "private_notes": True, "details": []}]}}
STATUSES = [{"id": 1, "name": "New"}, {"id": 2, "name": "W toku"}, {"id": 3, "name": "Do testu"},
            {"id": 5, "name": "Zamknięty"}, {"id": 6, "name": "Odrzucony"}]
MEMBERS = [{"id": 1, "project": {"id": 1}, "user": {"id": 6, "name": "Jan Kowalski"}},
           {"id": 2, "project": {"id": 1}, "user": {"id": 5, "name": "Anna Nowak"}},
           {"id": 3, "project": {"id": 1}, "user": {"id": 5, "name": "Anna Nowak"}},  # in two roles: listed once
           {"id": 4, "project": {"id": 1}, "group": {"id": 40, "name": "Frontend"}}]
ME = {"id": 7, "name": "Dawid Test"}
PEOPLE = {**{m.get("user", m.get("group"))["id"]: m.get("user", m.get("group")) for m in MEMBERS}, 7: ME}
MINE = {"issues": [
    {"id": 1234, "subject": ISSUE["issue"]["subject"], "status": {"id": 1, "name": "New"}, "updated_on": "2026-12-27T10:00:00Z",
     "project": {"id": 1, "name": "Shop"}},
    {"id": 1260, "subject": "Błąd logowania", "status": {"id": 2, "name": "W toku"}, "updated_on": "2026-12-26T10:00:00Z",
     "project": {"id": 1, "name": "Shop"}}],
    "total_count": 2}
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def ok(self):
        if self.headers.get("X-Redmine-API-Key") != KEY:
            self.send_response(401); self.end_headers(); return False
        return True
    def json(self, data):
        body = json.dumps(data).encode(); self.send_response(200)
        self.send_header("Content-Type", "application/json"); self.end_headers(); self.wfile.write(body)
    def page(self, key, items):  # a server that gives at most PAGE at a time, whatever the limit asked for
        found = re.search(r"[?&]offset=(\d+)", self.path)
        start = int(found.group(1)) if found else 0
        return {key: items[start:start + PAGE], "total_count": len(items), "offset": start, "limit": PAGE}
    def do_GET(self):
        if not self.ok(): return
        if self.path.startswith("/issues/1234.json"):
            issue = dict(ISSUE["issue"])
            if "allowed_statuses" in self.path:  # Redmine 5+: where the workflow lets you move it from here
                issue["allowed_statuses"] = [s for s in STATUSES if s["id"] in (issue["status"]["id"], 2, 3, 5)]
            self.json({"issue": issue})
        elif self.path.startswith("/issues.json?") and "assigned_to_id=me" in self.path and "status_id=open" in self.path:
            self.json(self.page("issues", MINE["issues"]))
        elif self.path == "/issue_statuses.json":
            self.json({"issue_statuses": STATUSES})
        elif self.path.startswith("/projects/1/memberships.json"):
            self.json(self.page("memberships", MEMBERS))
        elif self.path == "/users/current.json":
            self.json({"user": ME})
        else:
            self.send_response(404); self.end_headers()
    def do_PUT(self):
        if not self.ok(): return
        data = self.rfile.read(int(self.headers["Content-Length"]))
        open(sys.argv[2], "wb").write(data)
        issue = json.loads(data)["issue"]
        sid = issue.get("status_id")
        if sid and sid != 6:
            ISSUE["issue"]["status"] = next(s for s in STATUSES if s["id"] == sid)
        if "assigned_to_id" in issue:
            who = issue["assigned_to_id"]
            if who == "":
                ISSUE["issue"].pop("assigned_to", None)
            elif int(who) in PEOPLE:
                ISSUE["issue"]["assigned_to"] = PEOPLE[int(who)]
            else:
                self.send_response(422); self.end_headers(); return
        self.send_response(204); self.end_headers()
HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
