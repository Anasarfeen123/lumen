"""Lumen's tabs: plain words with room round them; the active one on a lighter pill."""
from kitty.fast_data_types import Screen
from kitty.tab_bar import DrawData, ExtraData, TabBarData, as_rgb
from kitty.utils import color_as_int


def draw_tab(draw_data: DrawData, screen: Screen, tab: TabBarData, before: int, max_title_length: int,
             index: int, is_last: bool, extra_data: ExtraData) -> int:
    bar = as_rgb(color_as_int(draw_data.default_bg))
    pill = as_rgb(color_as_int(draw_data.active_bg if tab.is_active else draw_data.inactive_bg))
    ink = as_rgb(color_as_int(draw_data.active_fg if tab.is_active else draw_data.inactive_fg))
    title = tab.title.strip() or 'shell'
    if title.startswith(('/', '~/')):
        title = title.rstrip('/').rsplit('/', 1)[-1] or title
    if tab.needs_attention:
        title = '● ' + title
    percent = getattr(tab, 'last_focused_progress_percent', '') or ''
    if percent:
        title += ' ' + str(percent).strip()
    room = 28 if screen.columns > 110 else max(1, min(28, max_title_length - 5))
    if len(title) > room:
        title = title[:room - 1] + '…'
    screen.cursor.bold = screen.cursor.italic = False

    def put(text: str, fg: int, bg: int) -> None:
        screen.cursor.fg, screen.cursor.bg = fg, bg
        screen.draw(text)
    if tab.is_active:
        put('\ue0b6', pill, bar)
        put(f' {title} ', ink, pill)
        put('\ue0b4', pill, bar)
    else:
        put(f'  {title}  ', ink, bar)
    end = screen.cursor.x
    if not is_last:
        put(' ', ink, bar)
    return end
