"""Runs EasyFind inside a fresh lupa Lua runtime per test."""

from pathlib import Path

import pytest
from lupa import LuaRuntime

TESTS_DIR = Path(__file__).resolve().parent
ADDON_DIR = TESTS_DIR.parent


class Addon:
    def __init__(self, lua, ns):
        self.lua = lua
        self.g = lua.globals()
        self.ns = ns
        self.t = self.g.WOWTEST

    def fire(self, event, *args):
        self.t.Fire(event, *args)

    def tick(self):
        self.ns.Tick()

    def wait(self, seconds):
        self.t.time = self.t.time + seconds

    def list_player(self, result_id, name):
        self.t.results[result_id] = self.lua.table_from({"leaderName": name})

    def set_who(self, *rows):
        self.t.who = self.lua.table_from([self.lua.table_from(r) for r in rows])

    def set_friends(self, *rows):
        self.t.friends = self.lua.table_from([self.lua.table_from(r) for r in rows])

    def set_guild(self, *rows):
        self.t.guild = self.lua.table_from([self.lua.table_from(r) for r in rows])

    def open_lfg(self):
        self.g.LFGBrowseFrame.shown = True

    def point_at(self, result_id):
        """Put the mouse over a child of the LFG entry for result_id (None: over nothing)."""
        if result_id is None:
            self.t.focus = None
            return None
        entry = self.t.New("Button")
        entry.resultID = result_id
        child = self.t.New("Frame")
        child.parent = entry
        self.t.focus = child
        return child

    def hover(self, result_id):
        """point_at, then run one tick."""
        child = self.point_at(result_id)
        self.tick()
        return child

    def frame(self, dt):
        """One rendered frame of dt seconds through the addon's OnUpdate driver."""
        driver = self.g.EasyFindDriver
        driver.scripts.OnUpdate(driver, dt)

    def shift_click(self, frame):
        self.t.shift = True
        frame.hooks.OnMouseDown(frame, "LeftButton")
        self.t.shift = False

    @property
    def tip(self):
        return self.g.EasyFindTooltip

    def tip_text(self):
        tip = self.tip
        return tip.text if tip is not None and tip.shown else None

    @property
    def sent(self):
        return list(self.t.sentWho.values())


@pytest.fixture
def addon():
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute((TESTS_DIR / "wow_stubs.lua").read_text(encoding="utf-8"))
    ns = lua.table()
    toc = (ADDON_DIR / "EasyFind.toc").read_text(encoding="utf-8").splitlines()
    files = [line.strip() for line in toc if line.strip().endswith(".lua")]
    for name in files:
        chunk = lua.execute(
            "return function(src, name) return assert(load(src, '@' .. name)) end"
        )((ADDON_DIR / name).read_text(encoding="utf-8"), name)
        chunk("EasyFind", ns)
    return Addon(lua, ns)
