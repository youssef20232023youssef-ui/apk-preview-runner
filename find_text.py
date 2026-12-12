"""Find a node by its exact text and print its tap point.

The bottom-most match wins: a tab label also appears as a card heading on the home screen,
and tapping the heading switches nothing.
"""
import re
import sys

want = sys.argv[1]
hits = []
xml = open('/tmp/ui.xml', encoding='utf-8').read()
for node in re.findall(r'<node[^>]*/?>', xml):
    text = (re.search(r'text="([^"]*)"', node) or [None, ''])[1]
    box = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', node)
    if not box:
        continue
    if text.strip() == want:
        x1, y1, x2, y2 = map(int, box.groups())
        hits.append(((y1 + y2) // 2, (x1 + x2) // 2))
if hits:
    y, x = max(hits)
    print(x, y)
