def test_nothing_shown_while_lfg_closed(addon):
    addon.list_player(1, "Bob")
    addon.hover(1)
    assert addon.tip_text() is None


def test_unknown_player_hints_shift_click(addon):
    addon.open_lfg()
    addon.list_player(1, "Bob")
    addon.hover(1)
    assert "Shift+click" in addon.tip_text()


def test_guildmate_zone_shown(addon):
    addon.set_guild(("Bob-Realm", "Duskwood", True))
    addon.open_lfg()
    addon.list_player(1, "Bob")
    addon.hover(1)
    assert "Duskwood" in addon.tip_text()
    assert "guild" in addon.tip_text()


def test_offline_guildmate_ignored(addon):
    addon.set_guild(("Bob", "Duskwood", False))
    addon.open_lfg()
    addon.list_player(1, "Bob")
    addon.hover(1)
    assert "Duskwood" not in addon.tip_text()


def test_friend_zone_shown(addon):
    addon.set_friends(("Bob", "Westfall", True))
    addon.open_lfg()
    addon.list_player(1, "Bob")
    addon.hover(1)
    assert "Westfall" in addon.tip_text()


def test_opening_lfg_refreshes_guild_roster(addon):
    addon.set_guild(("Someone", "Duskwood", True))
    addon.open_lfg()
    addon.tick()
    assert addon.t.rosterAsked is True


def test_any_who_result_is_remembered(addon):
    addon.set_who(("Bob", "Redridge Mountains"))
    addon.fire("WHO_LIST_UPDATE")
    addon.open_lfg()
    addon.list_player(1, "Bob")
    addon.hover(1)
    assert "Redridge Mountains" in addon.tip_text()
    assert "who" in addon.tip_text()


def test_shift_click_sends_quiet_who(addon):
    addon.open_lfg()
    addon.list_player(1, "Bob-Realm")
    frame = addon.hover(1)
    addon.shift_click(frame)
    assert addon.sent == ['n-"Bob"']
    # the Friends window is kept from popping open with the answer
    assert addon.g.FriendsFrame.events["WHO_LIST_UPDATE"] is None
    addon.tick()
    assert "looking up" in addon.tip_text()


def test_who_answer_updates_tooltip(addon):
    addon.open_lfg()
    addon.list_player(1, "Bob")
    frame = addon.hover(1)
    addon.shift_click(frame)
    addon.set_who(("Bob", "Elwynn Forest"))
    addon.fire("WHO_LIST_UPDATE")
    addon.tick()
    assert "Elwynn Forest" in addon.tip_text()
    assert addon.g.FriendsFrame.events["WHO_LIST_UPDATE"] is True


def test_empty_who_answer_says_not_found(addon):
    addon.open_lfg()
    addon.list_player(1, "Bob")
    frame = addon.hover(1)
    addon.shift_click(frame)
    addon.fire("WHO_LIST_UPDATE")
    addon.tick()
    assert "not found" in addon.tip_text()


def test_who_timeout_says_not_found(addon):
    addon.open_lfg()
    addon.list_player(1, "Bob")
    frame = addon.hover(1)
    addon.shift_click(frame)
    addon.wait(6)
    addon.tick()
    assert "not found" in addon.tip_text()
    assert addon.g.FriendsFrame.events["WHO_LIST_UPDATE"] is True


def test_plain_click_sends_nothing(addon):
    addon.open_lfg()
    addon.list_player(1, "Bob")
    frame = addon.hover(1)
    frame.hooks.OnMouseDown(frame, "LeftButton")
    assert addon.sent == []


def test_no_who_when_zone_known(addon):
    addon.set_friends(("Bob", "Westfall", True))
    addon.open_lfg()
    addon.list_player(1, "Bob")
    frame = addon.hover(1)
    addon.shift_click(frame)
    assert addon.sent == []


def test_tooltip_hides_when_mouse_leaves(addon):
    addon.open_lfg()
    addon.list_player(1, "Bob")
    addon.hover(1)
    addon.t.focus = None
    addon.tick()
    assert addon.tip_text() is None


def test_leaving_entry_hides_at_once(addon):
    addon.set_friends(("Bob", "Westfall", True))
    addon.open_lfg()
    addon.list_player(1, "Bob")
    frame = addon.hover(1)
    frame.hooks.OnLeave(frame)
    assert addon.tip_text() is None


def test_entering_entry_shows_at_once(addon):
    addon.set_friends(("Bob", "Westfall", True))
    addon.open_lfg()
    addon.list_player(1, "Bob")
    frame = addon.hover(1)
    frame.hooks.OnLeave(frame)
    frame.hooks.OnEnter(frame)
    assert "Westfall" in addon.tip_text()


def test_switching_player_updates_before_next_tick(addon):
    addon.set_friends(("Bob", "Westfall", True), ("Ann", "Duskwood", True))
    addon.open_lfg()
    addon.list_player(1, "Bob")
    addon.list_player(2, "Ann")
    addon.hover(1)
    driver = addon.g.EasyFindDriver
    driver.scripts.OnUpdate(driver, 1)    # start a fresh tick window
    other = addon.t.New("Button")
    other.resultID = 2
    addon.t.focus = other
    driver.scripts.OnUpdate(driver, 0.01)  # well inside the tick window
    assert "Duskwood" in addon.tip_text()
