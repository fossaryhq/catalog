import base64
import json
import sys
import urllib.error
import urllib.request

base, action, statefile = sys.argv[1:]
state = json.load(open(statefile))
username = state["username"]
password = state["password"]
DASHBOARD = {
    "uid": "fossary-smoke",
    "title": "Fossary smoke dashboard",
    "schemaVersion": 39,
    "version": 1,
    "panels": [],
}


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def request(path, method="GET", body=None, user_password=None):
    token = base64.b64encode(f"{username}:{user_password or password}".encode()).decode()
    headers = {"Accept": "application/json", "Authorization": f"Basic {token}"}
    data = None
    if body is not None:
        data = json.dumps(body).encode()
        headers["Content-Type"] = "application/json"
    req = urllib.request.Request(base + path, data=data, headers=headers, method=method)
    opener = urllib.request.build_opener(NoRedirect)
    try:
        response = opener.open(req, timeout=30)
        return response.status, response.read().decode()
    except urllib.error.HTTPError as error:
        return error.code, error.read().decode()


def expect(path, method="GET", body=None, expected=200, user_password=None):
    status, content = request(path, method, body, user_password)
    assert status == expected, (method, path, status, expected, content[:300])
    return content


def dashboard():
    content = expect("/api/dashboards/uid/fossary-smoke")
    return json.loads(content)["dashboard"]


if action == "seed":
    expect("/api/org")
    expect("/api/org", user_password="wrong-password", expected=401)
    created = json.loads(expect("/api/dashboards/db", "POST", {"dashboard": DASHBOARD, "overwrite": False}))
    assert created["status"] == "success", created
    assert dashboard()["title"] == DASHBOARD["title"]
elif action == "gone":
    expect("/api/org")
    expect("/api/dashboards/uid/fossary-smoke", expected=404)
elif action == "verify":
    expect("/api/org")
    assert dashboard()["title"] == DASHBOARD["title"]
else:
    raise SystemExit(f"unknown action: {action}")
