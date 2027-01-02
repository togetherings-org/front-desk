#!/usr/bin/env python3
"""The home page and the menu in Chromium, for tests/browser.sh: python3 browser.py PORT.

Kolibri and Calibre-Web are stand-ins that share one memory: who is signed in to Kolibri, and to each app.
"""
import http.server
import json
import sys
import threading

from playwright.sync_api import sync_playwright

BOX = "http://box.lan:" + sys.argv[1]
PEOPLE = {"isatu": "Isatu Kamara", "mohamed": "Mohamed Sesay"}
state = {"kolibri": None, "books": None}


class App(http.server.BaseHTTPRequestHandler):
    def reply(self, body, kind="text/html", status=200, to=None):
        self.send_response(status)
        self.send_header("Content-Type", kind)
        if to:
            self.send_header("Location", to)
        self.end_headers()
        self.wfile.write(body.encode())

    def do_POST(self):
        self.rfile.read(int(self.headers.get("Content-Length") or 0))
        if self.path not in ("/kolibri/front-desk/api/who/", "/kolibri/front-desk/api/sign-out/"):
            return self.reply("", status=404)
        if self.headers.get("X-Front-Desk") != "1":
            return self.reply("", status=403)
        if self.path.endswith("/sign-out/"):
            state["kolibri"] = None
        who = state["kolibri"]
        self.reply(json.dumps({"id": who, "username": who, "full_name": PEOPLE.get(who)}), "application/json")

    def do_GET(self):
        who = state["books"]
        if self.path == "/books/logout":
            state["books"] = None
            return self.reply("", status=302, to="/books/login")
        if self.path == "/books/login/oidc":
            state["books"] = state["kolibri"]
            return self.reply("", status=302, to="/books/")
        if self.path.startswith("/books/login"):
            return self.reply('<html><body><form method="POST"><input name="username"><input name="password" type="password"><a id="oidc_login" href="/books/login/oidc">Log in with Kolibri</a></form></body></html>')
        if self.path.startswith("/books/") and not who:
            return self.reply("", status=302, to="/books/login")
        name = '<a id="top_user">%s</a><a id="logout" href="/books/logout">Logout</a>' % who if who else ""
        self.reply("<html><body>%s</body></html>" % name)

    do_HEAD = do_GET

    def log_message(self, *args):
        pass


for port in (8009, 8083):
    threading.Thread(target=http.server.ThreadingHTTPServer(("127.0.0.1", port), App).serve_forever, daemon=True).start()

LABEL = """t => { const h = document.getElementById("box-toolbar"), a = h && h.shadowRoot.querySelector(".account");
  return a && (a.getAttribute("aria-label") || "").includes(t); }"""
with sync_playwright() as p:
    browser = p.chromium.launch(args=["--host-resolver-rules=MAP box.lan 127.0.0.1", "--no-proxy-server"])
    page = browser.new_page()
    errors = []
    page.on("pageerror", lambda e: errors.append(str(e)))

    def account(text):
        page.wait_for_function(LABEL, arg=text, timeout=15000)

    print("- The home page: its name, its groups, and the menu in its header")
    page.goto(BOX + "/home/")
    page.get_by_text("Lessons (Kolibri)").wait_for()
    assert page.title() == "Test library", page.title()
    assert page.locator("#box-toolbar-slot #box-toolbar").count() == 1
    assert page.get_by_role("button", name="Learn").count() == 1
    assert page.get_by_text("USB stick").count() == 0, "there's no stick, so no tile"
    account("not signed in")

    print("- The apps from any page")
    state["kolibri"] = "isatu"
    page.goto(BOX + "/books/login/oidc")
    account("signed in as Isatu Kamara")
    page.locator("#box-toolbar .apps").click()
    assert page.locator("#box-toolbar .home-link").get_attribute("href") == "/home/"
    assert "Box Home" in page.locator("#box-toolbar .home-link").inner_text()

    print("- Which tile you're in: Books and Videos are pages of one library")
    for address, tile in (("books/stored", "Books"), ("videos/new/0/page/2", "Videos"), ("book/12", None), ("", None)):
        page.goto(BOX + "/books/" + address)
        account("signed in as Isatu Kamara")
        page.locator("#box-toolbar .apps").click()
        page.locator("#box-toolbar .group-button").first.wait_for()
        opened = page.locator("#box-toolbar .group-button[aria-expanded=true]").all_inner_texts()
        here = page.locator("#box-toolbar .tile-link[aria-current]").all_inner_texts()
        assert len(opened) == 1 and opened[0].startswith("Library"), (address, opened)
        assert here == ([tile] if tile else []), (address, here)

    print("- The theme chosen in the menu, on the home page too")
    page.keyboard.press("Escape")
    page.locator("#box-toolbar .account").click()
    page.locator("#box-toolbar select").first.select_option("dark")
    page.goto(BOX + "/home/")
    assert page.locator("html").get_attribute("data-theme") == "dark"
    blue = page.locator("#box-toolbar .bt").evaluate("e => getComputedStyle(e).backgroundColor")
    assert blue == "rgb(31, 68, 128)", blue  # the same as in the light theme, and as Edugame's
    account("signed in as Isatu Kamara")

    print("- A shared computer: when someone else signs in to Kolibri, the last person is signed out of Books")
    state["kolibri"] = "mohamed"
    page.goto(BOX + "/home/")
    account("Mohamed Sesay")
    page.wait_for_timeout(1500)
    assert state["books"] is None, "Isatu is still signed in to Books"

    print("- Sign out, from the home page: out of everything")
    page.goto(BOX + "/books/login/oidc")
    account("signed in as Mohamed Sesay")
    page.goto(BOX + "/home/")
    account("Mohamed Sesay")
    page.locator("#box-toolbar .account").click()
    page.locator("#box-toolbar").get_by_role("button", name="Sign out").click()
    account("not signed in")
    assert state == {"kolibri": None, "books": None}, state

    print("- An app's sign-in page puts Kolibri first")
    page.goto(BOX + "/books/login")
    page.locator("#front-desk-sign-in").wait_for()
    assert not errors, errors
    browser.close()
