"""Tap point of the node whose content-desc matches exactly.

The approve and reject actions carry the payment id in their accessibility description, so a
driver can address the action that belongs to a named payment instead of the nearest one.
"""
import re
import sys

want = sys.argv[1]
xml = open('/tmp/ui.xml', encoding='utf-8').read()
for node in re.findall(r'<node[^>]*/?>', xml):
    desc = (re.search(r'content-desc="([^"]*)"', node) or [None, ''])[1].strip()
    box = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', node)
    if desc == want and box:
        x1, y1, x2, y2 = map(int, box.groups())
        print((x1 + x2) // 2, (y1 + y2) // 2)
        break
