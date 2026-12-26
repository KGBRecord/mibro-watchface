#!/usr/bin/env python3
"""Install a built face on the watch through Mibro Fit on an Android phone.

Only after the owner approved this face: a bad face can bootloop the watch.
Usage: python3 tools/install.py faces/<name>/15413_1_dial.zip --approved
Open Mibro Fit on the face "Abstract" (Watch Face Store, Me) first.
"""
import os, re, subprocess, sys, time

CACHE = '/sdcard/Android/data/com.xiaoxun.xunoversea.mibrofit/files/DCIM/dial/15413_1_dial.zip'
# ponytail: the bin icon has no text, so it is tapped at its place on a 1440 x 3040 screen, scaled
TRASH = (85 / 1440, 2850 / 3040)


def adb(*args):
    return subprocess.run(['adb', *args], check=True, capture_output=True, text=True).stdout


def find(label):
    adb('shell', 'uiautomator', 'dump', '/sdcard/u.xml')
    xml = adb('shell', 'cat', '/sdcard/u.xml')
    m = re.search(rf'text="{re.escape(label)}"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml)
    return m and ((int(m[1]) + int(m[3])) // 2, (int(m[2]) + int(m[4])) // 2)


def tap(point, wait=5):
    adb('shell', 'input', 'tap', str(point[0]), str(point[1]))
    time.sleep(wait)


def need(label):
    return find(label) or sys.exit(f'"{label}" is not on the screen; stopped here')


def main():
    if len(sys.argv) != 3 or sys.argv[2] != '--approved' or not os.path.isfile(sys.argv[1]):
        sys.exit(__doc__)
    need('Watch face details')
    need('Abstract')
    w, h = map(int, re.findall(r'(\d+)x(\d+)', adb('shell', 'wm', 'size'))[-1])
    if find('Installed'):
        tap((round(TRASH[0] * w), round(TRASH[1] * h)), 3)
        tap(need('Confirm'), 6)
    adb('push', sys.argv[1], CACHE)  # after deleting: the app removes its cached zip
    adb('logcat', '-c')
    tap(need('Installation'))
    for _ in range(40):
        time.sleep(5)
        result = re.findall(r'bleShellComplete.*', adb('logcat', '-d'))
        if result:
            print(result[-1])
            sys.exit(0 if 'success=true' in result[-1] else 1)
    sys.exit('no transfer result after 200 s')


if __name__ == '__main__':
    main()
