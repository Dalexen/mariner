#!/usr/bin/env python3
"""Drives a real Mariner.app and checks what it does. Usage: end_to_end.py <Mariner.app> [screenshot folder]"""
import http.server  # Serves the test pages.
import json  # The language of Marionette, Gecko's remote control.
import os  # Paths and environment.
import socket  # The connection to Marionette.
import subprocess  # Starts the app.
import sys  # Command line and exit code.
import tempfile  # A profile that is thrown away.
import threading  # Runs the server beside the test.
import time  # Waiting.

# The pages that the test visits.
PAGES = {
    "/one": ("text/html", b"<title>Page One</title><link rel=icon href=/icon.png><a id=a href=/two>two</a> <a id=b href=/two target=_blank>blank</a><p>needle needle needle</p><input id=i>"),  # Links, words and a field.
    "/two": ("text/html", b"<title>Page Two</title><h1>Two</h1><button id=f onclick='document.body.requestFullscreen()'>full</button>"),  # A second page.
    "/file": ("application/octet-stream", b"x" * 5000),  # A download.
    "/icon.png": ("image/png", bytes.fromhex("89504e470d0a1a0a0000000d4948445200000001000000010806000000" "1f15c4890000000d49444154789c6360606060000000050001a5f645400000000049454e44ae426082")),  # The smallest picture there is.
}


class Pages(http.server.BaseHTTPRequestHandler):  # Answers from memory.
    """Serves the pages above."""

    def do_GET(self):
        """Answers one request."""
        kind, body = PAGES.get(self.path.split("?")[0], ("text/plain", b"nothing here"))  # Unknown pages are harmless.
        self.send_response(200)  # All is well.
        self.send_header("Content-Type", kind)  # What it is.
        self.send_header("Content-Length", str(len(body)))  # How long it is.
        if self.path == "/file":  # The download needs one more line.
            self.send_header("Content-Disposition", 'attachment; filename="mariner-test.bin"')  # Save it, do not show it.
        self.end_headers()  # The content follows.
        self.wfile.write(body)  # Send it.

    def log_message(self, *arguments):  # Called for every request.
        """Keeps the output clean."""


class Marionette:
    """Speaks Gecko's remote control protocol."""

    def __init__(self, port):
        """Connects as soon as the app listens."""
        deadline = time.time() + 30  # Long enough for a slow Mac.
        while True:  # Try again and again.
            try:  # The app may still be starting.
                self.socket = socket.create_connection(("127.0.0.1", port), timeout=20)  # Only this Mac.
                break  # Connected.
            except OSError:  # Nobody listens yet.
                if time.time() > deadline:  # Enough is enough.
                    raise  # Report the problem.
                time.sleep(0.2)  # Wait a moment.
        self.number = 0  # Counts the commands.
        self.read()  # The app introduces itself.
        self.call("WebDriver:NewSession", {"strictFileInteractability": False})  # Begin.
        self.call("Marionette:SetContext", {"value": "chrome"})  # Work in the window, not in the page.

    def read(self):  # Waits until a message is there.
        """Reads one message, which starts with its length and a colon."""
        head = b""  # The length.
        while not head.endswith(b":"):  # Up to the colon.
            piece = self.socket.recv(1)  # One sign at a time.
            if not piece:  # The app is gone.
                raise ConnectionError("Mariner closed the connection")  # Say so.
            head += piece  # Collect it.
        body = b""  # The message itself.
        while len(body) < int(head[:-1]):  # Until it is complete.
            body += self.socket.recv(int(head[:-1]) - len(body))  # It may come in parts.
        return json.loads(body)  # Turn it into Python values.

    def call(self, name, values):  # Waits for the answer as well.
        """Sends one command and returns the answer."""
        self.number += 1  # Each has its own number.
        text = json.dumps([0, self.number, name, values]).encode()  # The protocol's form.
        self.socket.sendall(str(len(text)).encode() + b":" + text)  # Length, colon, message.
        _, _, error, result = self.read()  # The answer has four parts.
        if error:  # Something went wrong.
            raise RuntimeError(f"{error['error']}: {error['message']}")  # Say what.
        return result  # The useful part.

    def run(self, script, *arguments):  # Takes the script and its values.
        """Runs a script in the browser window and returns its result."""
        values = {"script": script, "args": list(arguments), "sandbox": "system", "newSandbox": False, "scriptTimeout": 15000}  # With full rights.
        return self.call("WebDriver:ExecuteScript", values)["value"]  # The script may return a promise.


def main():  # Called once, at the bottom.
    """Runs every check and reports the result."""
    app = os.path.abspath(sys.argv[1])  # The app under test.
    pictures = sys.argv[2] if len(sys.argv) > 2 else None  # Where screenshots go, if anywhere.
    server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Pages)  # Any free port.
    threading.Thread(target=server.serve_forever, daemon=True).start()  # Beside the test.
    base = f"http://localhost:{server.server_port}"  # Where the pages are.
    profile = tempfile.mkdtemp(prefix="mariner-test-")  # Never the user's own profile.
    with socket.socket() as probe:  # Looks for a free port.
        probe.bind(("127.0.0.1", 0))  # The system picks one.
        port = probe.getsockname()[1]  # Remember it.
    with open(os.path.join(profile, "user.js"), "w") as settings:  # Settings for this test only.
        settings.write(f'user_pref("marionette.port", {port});\n')  # Where to listen.
        settings.write(f'user_pref("browser.download.dir", {json.dumps(profile)});\n')  # Not into the real Downloads folder.
        settings.write('user_pref("browser.download.folderList", 2);\n')  # Two means the folder above.
        settings.write('user_pref("browser.dom.window.dump.enabled", true);\nuser_pref("devtools.console.stdout.chrome", true);\nuser_pref("javascript.options.showInConsole", true);\n')  # Write errors to the log.
    log = open(os.path.join(profile, "log.txt"), "w+")  # Everything that the app says.
    program = os.path.join(app, "Contents/MacOS/Mariner")  # The program file.
    command = [program, "-profile", profile, "-marionette", "-remote-allow-system-access", f"{base}/one"]  # Starts it with a page.
    process = subprocess.Popen(command, stdout=log, stderr=log)  # Go.
    failures = []  # What went wrong.

    def check(name, condition, seconds=10):  # Called for every step.
        """Waits until a condition holds, and reports it."""
        deadline = time.time() + seconds  # Not for ever.
        value = None  # The last result.
        while time.time() < deadline:  # Try again and again.
            try:  # The window may be busy.
                value = condition()  # Look.
                if value:  # It holds.
                    print(f"ok    {name}", flush=True)  # Say so.
                    return value  # Useful for the next step.
            except (RuntimeError, KeyError, IndexError) as error:  # Not yet, or never.
                value = error  # Remember why.
            time.sleep(0.1)  # Wait a moment.
        print(f"FAIL  {name}: {value!r}", flush=True)  # Say so.
        failures.append(name)  # And remember it.
        return None  # Nothing useful.

    def picture(name):  # Called now and then.
        """Takes a picture of the app's window, if pictures are wanted."""
        if pictures:  # Only on request.
            source = 'import CoreGraphics\nfor w in CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as! [[String: Any]] where w["kCGWindowOwnerPID"] as? Int == ' + str(process.pid) + ' && w["kCGWindowLayer"] as? Int == 0 { print(w["kCGWindowNumber"]!); break }'  # Asks macOS for the window's number.
            number = subprocess.run(["swift", "-"], input=source, capture_output=True, text=True).stdout.strip()  # Run it.
            os.makedirs(pictures, exist_ok=True)  # Make the folder.
            subprocess.run(["screencapture", "-x", "-o", "-l", number, os.path.join(pictures, name + ".png")])  # Only this window.

    try:  # Clean up in every case.
        gecko = Marionette(port)  # Connect.
        order = lambda action, **values: gecko.run("Mariner.receive(JSON.stringify(arguments[0]))", {"action": action, **values})  # Speaks as Swift would.
        state = lambda expression: gecko.run(f"return {expression}")  # Looks at the window.
        page = lambda script: gecko.run("return Mariner.selected.browser.browsingContext.currentWindowGlobal.getActor('MarionetteCommands').executeScript('document.notifyUserGestureActivation(); ' + arguments[0], [], { sandboxName: 'system', newSandbox: true })", script)  # Runs a script in the page, as if the user had just clicked.
        check("the window starts", lambda: state("!!Mariner.selected"), 20)  # Swift opened the first tab.
        # Slips in between Mariner and Swift.
        gecko.run("""
            globalThis.messages = []; const post = Mariner.post;
            Mariner.post = function (type, data) { messages.push({ type, ...data }); return post.call(this, type, data); };
            """)  # Records every message to Swift.
        last = lambda kind: gecko.run("return messages.findLast(message => message.type === arguments[0]) ?? null", kind)  # The newest message of a kind.
        check("the command line address loads", lambda: state("Mariner.selected.title") == "Page One")  # Its title arrived.
        check("the address reaches Swift", lambda: (last("page") or {}).get("url", "").endswith("/one") or order("zoom", step=0))  # Zooming makes the window report.
        check("the page has its own process", lambda: state("Mariner.selected.browser.remoteType").startswith("web"))  # Never the browser's process.
        check("the page's icon arrives", lambda: state("Mariner.selected.icon").startswith("data:image/png"))  # As a picture.
        check("the bars leave room for the page", lambda: state("document.getElementById('pages').getBoundingClientRect().top") > 60)  # Swift sent the size.
        check("web pages are sandboxed", lambda: state("Services.prefs.getIntPref('security.sandbox.content.level')") >= 3)  # As strictly as in Firefox.
        picture("page")  # For people.
        order("navigate", url=f"{base}/two")  # Go on.
        check("an address opens", lambda: state("Mariner.selected.title") == "Page Two")  # The next page.
        check("Back becomes possible", lambda: state("Mariner.selected.browser.canGoBack"))  # There is an earlier page.
        order("back")  # Go back.
        check("Back works", lambda: state("Mariner.selected.title") == "Page One")  # The first page.
        order("forward")  # Go forward.
        check("Forward works", lambda: state("Mariner.selected.title") == "Page Two")  # The second page.
        order("back")  # Back to the page with the links.
        check("Back works twice", lambda: state("Mariner.selected.title") == "Page One")  # The first page.
        order("find", text="needle")  # Look for a word.
        check("Find counts the matches", lambda: (last("matches") or {}).get("total") == 3)  # There are three.
        order("find", text="haystack")  # Look for a word that is not there.
        check("Find reports a missing word", lambda: (last("found") or {}).get("missing"))  # Turns the text red.
        order("endFind")  # Close the bar.
        order("zoom", step=1)  # Bigger.
        check("Zoom works", lambda: abs(state("Mariner.selected.browser.fullZoom") - 1.1) < 0.01)  # One step.
        order("zoom", step=0)  # Back to normal.
        page("document.getElementById('b').click()")  # A link that wants a tab of its own.
        check("a link opens a tab", lambda: state("Mariner.tabs.length") == 2 and state("Mariner.selected.title") == "Page Two")  # It came to the front.
        order("closeTab", id=state("Mariner.selected.id"))  # Close it.
        check("a tab closes", lambda: state("Mariner.tabs.length") == 1)  # One is left.
        order("reopenTab")  # Bring it back.
        check("a closed tab comes back", lambda: state("Mariner.tabs.length") == 2)  # Two again.
        order("moveTab", id=state("Mariner.tabs[1].id"), index=0)  # Pull it to the left.
        check("tabs can be moved", lambda: state("Mariner.tabs[0].title") == "Page Two")  # The order changed.
        order("selectTab", id=state("Mariner.tabs[1].id"))  # The other one.
        check("tabs can be switched", lambda: state("Mariner.selected.title") == "Page One")  # It is in front.
        page("document.getElementById('a').dispatchEvent(new MouseEvent('contextmenu', { bubbles: true, cancelable: true }))")  # A right-click, though not from a real mouse.
        check("a right-click is described", lambda: (last("contextMenu") or {}).get("link", "").endswith("/two"))  # With the link.
        order("toggleBookmark", url=f"{base}/one", title="Page One")  # Keep the page.
        check("a bookmark is kept", lambda: [item["title"] for item in (last("bookmarks") or {}).get("items", [])] == ["Page One"])  # One entry.
        picture("bookmark")  # For people.
        order("toggleBookmark", url=f"{base}/one", title="Page One")  # Let it go.
        check("a bookmark is removed", lambda: (last("bookmarks") or {}).get("items") == [])  # No entry.
        order("suggest", text="page tw", token=7)  # Type half a title.
        check("the history suggests pages", lambda: (last("suggestions") or {}).get("token") == 7 and any(item["title"] == "Page Two" for item in last("suggestions")["items"]))  # Found by its words.
        order("navigate", url=f"{base}/file")  # A file.
        check("a download finishes", lambda: (last("download") or {}).get("state") == "done" and last("download")["bytes"] == 5000)  # All of it.
        check("the file is on the disk", lambda: os.path.getsize(os.path.join(profile, "mariner-test.bin")) == 5000)  # Where it belongs.
        gecko.run("Mariner.selected.browser.browsingContext.currentWindowGlobal.getActor('Prompt')")  # The helper exists.
        page("setTimeout(() => { document.title = 'answer ' + confirm('Really?'); }, 0)")  # A page asks something.
        question = check("a page's question reaches Swift", lambda: last("question"))  # As a native sheet.
        picture("question")  # For people.
        if question:  # Only if it was asked.
            gecko.run("Mariner.post('cancelQuestion', { id: arguments[0] })", question["id"])  # Take the sheet down as well.
            order("answer", id=question["id"], button=0, checked=False, values={})  # Say yes.
            check("the answer reaches the page", lambda: state("Mariner.selected.title") == "answer true")  # It noticed.
        page("document.body.requestFullscreen()")  # The page wants the whole screen.
        check("a page fills the screen", lambda: state("document.documentElement.hasAttribute('inDOMFullscreen')") and state("document.getElementById('pages').getBoundingClientRect().top") == 0, 15)  # The bars are gone.
        order("exitFullscreen")  # Back to normal.
        check("full screen ends", lambda: not state("document.documentElement.hasAttribute('inDOMFullscreen')") and state("document.getElementById('pages').getBoundingClientRect().top") > 60, 15)  # The bars are back.
        order("newTab", url="", background=False)  # An empty tab.
        check("the start page opens", lambda: state("Mariner.selected.title") == "Start Page")  # The bundled one.
        check("the start page has no special rights", lambda: state("Mariner.selected.browser.isRemoteBrowser"))  # Not in the browser's process.
        time.sleep(0.5)  # Let it draw.
        picture("start")  # For people.
        order("navigate", url="http://localhost:4/")  # Nobody is there.
        check("an error page appears", lambda: state("Mariner.selected.browser.browsingContext.currentWindowGlobal.documentURI.spec").startswith("about:neterror"))  # Gecko's own.
        text = lambda: gecko.run("return Mariner.selected.browser.browsingContext.currentWindowGlobal.getActor('MarionetteCommands').executeScript('return document.body.innerText', [], { sandboxName: 'system', newSandbox: true })") or ""  # What the page says.
        check("the error page explains itself", lambda: "Try Again" in str(text()))  # Its texts were found.
        time.sleep(0.5)  # Let it draw.
        picture("error")  # For people.
        order("newWindow", isPrivate=True, url=f"{base}/one")  # A private window.
        check("a private window opens", lambda: gecko.run("return [...Services.wm.getEnumerator('navigator:browser')].some(w => w.Mariner?.isPrivate && w.Mariner.selected?.title === 'Page One')"))  # With its page.
        gecko.run("for (const w of Services.wm.getEnumerator('navigator:browser')) if (w.Mariner.isPrivate) w.close()")  # Close it.
        check("a private window closes", lambda: state("[...Services.wm.getEnumerator('navigator:browser')].length") == 1)  # One is left.
        order("closeWindow")  # The last window.
        check("closing the last window quits", lambda: process.poll() is not None)  # The program ended.
        check("it quits without an error", lambda: process.poll() == 0, 1)  # And cleanly.
        process = subprocess.Popen(command, stdout=log, stderr=log)  # Start it again.
        gecko = Marionette(port)  # Connect again; "order" and "state" use this one from now on.
        check("it starts a second time", lambda: state("Mariner.selected.title") == "Page One", 20)  # With the same profile.
        order("newWindow", isPrivate=False, url=f"{base}/two")  # A second window, so that Quit has more to do.
        check("a second window opens", lambda: state("[...Services.wm.getEnumerator('navigator:browser')].length") == 2)  # Both are there.
        order("quit")  # What the menu item does.
        check("Quit ends the program", lambda: process.poll() == 0)  # Cleanly, with all its windows.
    except (RuntimeError, OSError) as error:  # A step was impossible.
        print(f"FAIL  the test stopped: {error}")  # Say why.
        failures.append("the test stopped")  # And remember it.
    finally:  # In every case.
        if process.poll() is None:  # Still running.
            process.terminate()  # End it.
        server.shutdown()  # End the server.
        log.seek(0)  # Back to the start of the log.
        problems = [line.strip() for line in log if ("navigator.js" in line or "resource:///" in line or "Mariner" in line) and "rror" in line]  # Only Mariner's own errors.
        for line in dict.fromkeys(problems):  # Each once.
            print("log  ", line[:300])  # Show it.
    print(f"{len(failures)} failed" if failures else "All checks passed")  # The summary.
    return 1 if failures else 0  # For scripts.


if __name__ == "__main__":  # Not when it is imported.
    sys.exit(main())  # Run it.
