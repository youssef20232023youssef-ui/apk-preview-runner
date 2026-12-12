"""Tap point of the first node with `target` text below the node with `anchor` text.

The queue can hold more than one payment, so "the first رفض button" is the wrong button: it
belongs to whichever card is on top. This finds the action that sits under a named payment id.
"""
import re
import sys

anchor = sys.argv[1]
target = sys.argv[2]
nodes = []
xml = open('/tmp/ui.xml', encoding='utf-8').read()
for node in re.findall(r'<node[^>]*/?>', xml):
    text = (re.search(r'text="([^"]*)"', node) or [None, ''])[1].strip()
    box = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', node)
    if not box:
        continue
    x1, y1, x2, y2 = map(int, box.groups())
    if text:
        nodes.append((text, (y1 + y2) // 2, (x1 + x2) // 2))
anchors = [n for n in nodes if n[0] == anchor]
if not anchors:
    sys.exit(0)
_, anchor_y, _ = anchors[0]
below = [n for n in nodes if n[0] == target and n[1] > anchor_y]
if below:
    below.sort(key=lambda n: n[1])
    print(below[0][2], below[0][1])
