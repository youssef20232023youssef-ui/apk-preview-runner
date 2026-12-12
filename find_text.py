"""Find a node by its text and print its tap point.

argv: want, mode (exact|prefix), pick (bottom|top)

The bottom-most match is the default for tabs, because a tab label also appears as a card
heading on the home and tapping the heading switches nothing. The top-most is right for the
first row's action, where the newest item is at the top.
"""
import re
import sys

want = sys.argv[1]
mode = sys.argv[2] if len(sys.argv) > 2 else 'exact'
pick = sys.argv[3] if len(sys.argv) > 3 else 'bottom'
hits = []
xml = open('/tmp/ui.xml', encoding='utf-8').read()
for node in re.findall(r'<node[^>]*/?>', xml):
    text = (re.search(r'text="([^"]*)"', node) or [None, ''])[1].strip()
    box = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', node)
    if not box:
        continue
    hit = (text == want) if mode == 'exact' else text.startswith(want)
    if hit and text:
        x1, y1, x2, y2 = map(int, box.groups())
        hits.append(((y1 + y2) // 2, (x1 + x2) // 2))
if hits:
    y, x = max(hits) if pick == 'bottom' else min(hits)
    print(x, y)
