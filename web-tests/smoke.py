"""Browser smoke test; requires Python Playwright and Chromium."""
from playwright.sync_api import sync_playwright
import subprocess, time, os, sys
from pathlib import Path
root = Path(__file__).resolve().parents[1]
server = subprocess.Popen([sys.executable, "-m", "http.server", "8765", "--bind", "127.0.0.1", "--directory", str(root/"web")], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
try:
    time.sleep(.5)
    with sync_playwright() as p:
        executable = os.getenv("CHROMIUM_PATH")
        options = dict(headless=True, args=["--use-fake-device-for-media-stream","--use-fake-ui-for-media-stream","--no-sandbox"])
        if executable: options["executable_path"] = executable
        browser = p.chromium.launch(**options)
        ctx = browser.new_context(viewport={"width":390,"height":844}, permissions=["microphone"])
        page = ctx.new_page()
        errors=[]
        page.on("pageerror", lambda e: errors.append(str(e)))
        page.goto("http://127.0.0.1:8765/")
        assert page.locator("html").get_attribute("lang") == "de"
        assert page.get_by_role("heading",name="Sag etwas.").is_visible()
        assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
        assert page.evaluate("""() => {const a=getContext();const b=a.createBuffer(2,4,44100);b.getChannelData(0).set([1,2,3,4]);b.getChannelData(1).set([5,6,7,8]);const r=reverseBuffer(b,a);return Array.from(r.getChannelData(0)).join(',')==='4,3,2,1' && Array.from(r.getChannelData(1)).join(',')==='8,7,6,5'}""")
        page.get_by_role("button",name="Einstellungen").click()
        page.get_by_role("checkbox").check()
        page.get_by_role("button",name="Spielen").click()
        page.get_by_role("button",name="Party",exact=True).click()
        page.locator("#players").select_option("3")
        page.get_by_role("button",name="Spruch aufnehmen").click()
        page.get_by_role("button",name="Aufnahme stoppen").wait_for(timeout=15000)
        page.wait_for_timeout(1200)
        page.get_by_role("button",name="Aufnahme stoppen").click()
        page.get_by_role("heading",name="Hör genau hin.").wait_for(timeout=15000)
        page.get_by_role("button",name="Rückwärts anhören").click()
        page.get_by_role("button",name="Versuch aufnehmen").click()
        page.get_by_role("button",name="Aufnahme stoppen").wait_for(timeout=15000)
        page.wait_for_timeout(1200)
        page.get_by_role("button",name="Aufnahme stoppen").click()
        page.get_by_role("heading",name="Wie nah bist du dran?").wait_for(timeout=15000)
        page.get_by_role("button",name="4",exact=True).click()
        page.get_by_role("button",name="Runde abschließen").click()
        assert page.get_by_text("4 Pkt. · 1 Runde").is_visible()
        page.get_by_role("button",name="Nächste Person").click()
        assert page.get_by_text("Person 2 ist dran").is_visible()
        page.get_by_role("button",name="Verlauf").click()
        assert page.get_by_text("4/5",exact=True).is_visible()
        page.reload()
        page.get_by_role("button",name="Verlauf").click()
        assert page.get_by_text("4/5",exact=True).is_visible()
        page.get_by_role("button",name="Löschen",exact=True).click()
        assert page.get_by_text("Noch keine gespeicherten Runden.", exact=False).is_visible()
        page.get_by_role("button",name="Spielen").click()
        page.get_by_role("button",name="Wochenaufgabe").click()
        assert page.get_by_text("Aufgabe der Woche").is_visible()
        assert not errors, errors
        print("PASS: German UI, mobile viewport, stereo reversal, actual microphone capture, playback, imitation, rating, party turns, history persistence/deletion, and weekly prompt.")
        browser.close()
finally:
    server.terminate()
    server.wait()
