import http.cookiejar
import json
import re
import sys
import urllib.error
import urllib.parse
import urllib.request

base, action, statefile = sys.argv[1:]
state = json.load(open(statefile))
token = state["token"]
password = state["password"]
public_origin = state["origin"]
BOOKMARK = {
    "url": "https://example.com/linkding-smoke",
    "title": "Fossary smoke bookmark",
    "description": "Saved by the recipe smoke test",
    "notes": "Backup and restore marker",
    "tag_names": ["smoke", "fossary"],
}


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def call(path, method="GET", json_body=None, auth=True, expected=200):
    headers = {"Accept": "application/json"}
    body = None
    if auth:
        headers["Authorization"] = f"Token {token}"
    if json_body is not None:
        body = json.dumps(json_body).encode()
        headers["Content-Type"] = "application/json"
    request = urllib.request.Request(base + path, data=body, headers=headers, method=method)
    try:
        response = urllib.request.urlopen(request, timeout=30)
        status, content = response.status, response.read().decode()
    except urllib.error.HTTPError as error:
        status, content = error.code, error.read().decode()
    assert status == expected, (method, path, status, expected, content[:300])
    return content


def login(origin, user_password):
    """POST the login form from a given Origin; returns the HTTP status."""
    jar = http.cookiejar.CookieJar()
    opener = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar), NoRedirect)
    page = opener.open(base + "/login/", timeout=30).read().decode()
    csrf = re.search(r'name="csrfmiddlewaretoken" value="([^"]+)"', page).group(1)
    data = urllib.parse.urlencode({
        "csrfmiddlewaretoken": csrf,
        "username": state["username"],
        "password": user_password,
        "next": "",
    }).encode()
    request = urllib.request.Request(base + "/login/", data=data, method="POST", headers={
        "Origin": origin,
        "Referer": origin + "/login/",
    })
    try:
        return opener.open(request, timeout=30).status
    except urllib.error.HTTPError as error:
        return error.code


def find():
    result = json.loads(call("/api/bookmarks/?q=linkding-smoke"))
    return [item for item in result["results"] if item["url"] == BOOKMARK["url"]]


if action == "seed":
    # An unauthenticated API call is refused; the token works.
    call("/api/bookmarks/", auth=False, expected=401)
    call("/api/bookmarks/?disable_scraping=true", "POST", BOOKMARK, expected=201)
    items = find()
    assert len(items) == 1 and items[0]["title"] == BOOKMARK["title"], items
    assert sorted(items[0]["tag_names"]) == ["fossary", "smoke"], items
    # LD_CSRF_TRUSTED_ORIGINS must really be applied: the configured public origin is accepted,
    # a foreign origin is rejected before the credentials are even checked.
    good = login(public_origin, password)
    assert good == 302, f"login from trusted origin answered {good}"
    bad = login("https://evil.example", password)
    assert bad == 403, f"login from foreign origin answered {bad}"
    assert login(public_origin, "wrong-password") == 401, "a wrong password must be refused"
    html = urllib.request.urlopen(base + "/login/", timeout=30).read().decode()
    assert "Register" not in html and "Sign up" not in html, "public registration is not expected"
elif action == "gone":
    call("/api/bookmarks/", expected=401)
elif action == "verify":
    items = find()
    assert len(items) == 1 and items[0]["notes"] == BOOKMARK["notes"], items
    assert login(public_origin, password) == 302, "the admin account did not come back"
else:
    raise SystemExit(f"unknown action {action}")
print(f"smoke-api {action}: ok")
