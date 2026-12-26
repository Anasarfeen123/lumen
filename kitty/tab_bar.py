"""Lumen's tabs: plain words with room round them; the active one on a lighter pill.

Before the name: an accent dot when something in the tab wants you, a faint ring while an agent
is working there. Claude and Codex show their state in the window title (a turning braille mark
while busy, something else when it's your turn), so nothing has to be set up in them.
"""
from kitty.boss import get_boss
from kitty.fast_data_types import Color, Screen, get_options
from kitty.tab_bar import DrawData, ExtraData, TabAccessor, TabBarData, as_rgb
from kitty.utils import color_as_int

STAR = '✳'       # Claude, when it's not busy


def split_title(title: str) -> tuple[str, str]:
    """'⠂ Fix the login' → ('busy', 'Fix the login')."""
    title = title.strip()
    first, rest = title[:1], title[1:].strip()
    if first and '\u2800' <= first <= '\u28ff':
        return 'busy', rest
    if first == STAR:
        return '', rest
    return '', title


def short(title: str) -> str:
    """A folder is shown by its own name; 'user@host: ~/a/b' as 'b' too."""
    where = title.rsplit(': ', 1)[-1] if '@' in title.split(': ', 1)[0] else title
    if where.startswith(('/', '~/')) and ' ' not in where:
        return where.rstrip('/').rsplit('/', 1)[-1] or where
    return title


worked: set[int] = set()        # windows an agent was busy in since you last looked


def state(tab: TabBarData) -> str:
    try:
        real = get_boss().tab_for_id(tab.tab_id)
        states = {w.id: split_title(w.title)[0] for w in real} if real else {}
    except Exception:       # never lose the tab bar over a mark
        states = {}
    busy = {i for i, s in states.items() if s == 'busy'}
    worked.update(busy)
    if tab.is_active:
        worked.difference_update(states.keys() - busy)
    elif tab.needs_attention or worked & (states.keys() - busy):
        return 'wants you'
    return 'busy' if busy else ''


def ground_of(os_window_id: int, default: Color) -> Color:
    """The background of what's on show: Neovim sets its own, and the strip should belong to it."""
    try:
        w = get_boss().os_window_map[os_window_id].active_window
        return w.screen.color_profile.default_bg or default
    except Exception:
        return default


def draw_tab(draw_data: DrawData, screen: Screen, tab: TabBarData, before: int, max_title_length: int,
             index: int, is_last: bool, extra_data: ExtraData) -> int:
    behind = ground_of(draw_data.os_window_id, draw_data.default_bg)
    own = color_as_int(behind) != color_as_int(draw_data.default_bg)
    bar = as_rgb(color_as_int(behind))
    lifted = color_as_int(draw_data.active_bg)
    if own:         # the pill keeps its distance from a background that isn't the theme's
        fg = draw_data.active_fg
        lifted = sum(round(a * .86 + b * .14) << shift for a, b, shift in
                     ((behind.red, fg.red, 16), (behind.green, fg.green, 8), (behind.blue, fg.blue, 0)))
    pill = as_rgb(lifted)
    ink = as_rgb(color_as_int(draw_data.active_fg if tab.is_active else draw_data.inactive_fg))
    faint = as_rgb(color_as_int(draw_data.inactive_fg))
    accent = as_rgb(color_as_int(get_options().url_color))      # the theme's accent
    mark = state(tab)
    title = short(split_title(tab.title)[1]) or 'shell'
    try:
        percent = TabAccessor(tab.tab_id).progress_percent.strip()
    except Exception:
        percent = ''
    if percent.endswith('%'):
        title += ' ' + percent
    room = 28 if screen.columns > 110 else max(1, min(28, max_title_length - 7))
    if len(title) > room:
        title = title[:room - 1] + '…'
    screen.cursor.bold = screen.cursor.italic = False

    def put(text: str, fg: int, bg: int) -> None:
        screen.cursor.fg, screen.cursor.bg = fg, bg
        screen.draw(text)
    put('\ue0b6' if tab.is_active else ' ', pill, bar)
    ground = pill if tab.is_active else bar
    put(' ', ink, ground)
    if mark:
        put('● ' if mark == 'wants you' else '○ ', accent if mark == 'wants you' else faint, ground)
    put(title + ' ', ink, ground)
    put('\ue0b4' if tab.is_active else ' ', pill, bar)
    end = screen.cursor.x
    if not is_last:
        put(' ', ink, bar)
    elif own:       # to the edge; kitty clears whatever is right of the cursor
        put(' ' * (screen.columns - end), ink, bar)
    return end
