"""Compares each chapter's text from locator.lua (.lua.txt) with the browser's (.web.txt)."""
import glob
import sys

bad = 0
for web in sorted(glob.glob(sys.argv[1] + '/**/*.web.txt', recursive=True)):
    name = web[:-len('.web.txt')]
    a = open(web, encoding='utf-8').read()
    b = open(name + '.lua.txt', encoding='utf-8').read()
    units = len(a.encode('utf-16-le')) // 2
    if a == b:
        print('same', name, units)
        continue
    bad += 1
    i = next((k for k in range(min(len(a), len(b))) if a[k] != b[k]), min(len(a), len(b)))
    print('DIFFERENT', name, 'at', i, repr(a[max(0, i - 40):i + 40]), '|', repr(b[max(0, i - 40):i + 40]))
print(bad, 'different')
sys.exit(1 if bad else 0)
