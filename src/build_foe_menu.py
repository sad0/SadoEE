"""Writes the "Enemy strength" section (M_SQFOE.lua, issue #74) into the options page's menu, between its two marks.

    python src/build_foe_menu.py [SQOPT.menu]     (default: SadoEE/qol/SQOPT.menu)

Run it again after tools/build_opt_menu.py has made the page anew. The marks and steps of the bars are plain items,
each with its own place (no slider item, no cursor position read): the same under every UI mod, EEex and IEX.
RANGES and the number of levels must be those of M_SQFOE.lua (tests/enemy_strength.lua checks the steps).
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
START, END = '\t-- enemy strength: begin (src/build_foe_menu.py)\n', '\t-- enemy strength: end\n'
STEPS = [19, 16, 16, 26]           # HP, THAC0, AC, DAMAGE: (highest - lowest) / step + 1
LEVELS = 4
INK, PAPER, RED, GROOVE = '60 40 20 255', '236 218 180 255', '144 16 16 255', '148 122 88 255'
X0, X1 = 278, 626                  # the bars


def item(kind, area, *lines):
    return '\t%s\n\t{\n\t\tarea %d %d %d %d\n%s\t}\n' % ((kind,) + area + (''.join('\t\t%s\n' % l for l in lines),))


def fill(area, colour, shown='SQFoe_Shown()'):
    return item('label', area, 'enabled "%s"' % shown, 'fill ' + colour)


def text(area, lua, style, align, shown='SQFoe_Shown()'):
    return item('label', area, 'enabled "%s"' % shown, 'text lua "%s"' % lua, 'text style "%s"' % style,
                'text align ' + align)


def framed(x, y, w, h, colour, shown='SQFoe_Shown()'):
    return fill((x, y, w, h), INK, shown) + fill((x + 1, y + 1, w - 2, h - 2), colour, shown)


def button(area, lua, action):
    return item('button', area, 'enabled "SQFoe_Shown()"', 'text lua "%s"' % lua, 'text style "normal_parchment"',
                'text align center center', 'action "%s"' % action)


def section():
    out = []
    for n in range(1, LEVELS + 1):
        x = 244 + (n - 1) * 104
        out.append(framed(x, 110, 100, 32, PAPER))
        out.append(fill((x + 1, 111, 98, 30), RED, 'SQFoe_LevelShown(%d)' % n))
        out.append(button((x, 110, 100, 32), 'SQFoe_LevelText(%d)' % n, 'SQFoe_LevelClick(%d)' % n))
    for i, steps in enumerate(STEPS, 1):
        y = 160 + (i - 1) * 74
        at = [round(X0 + (X1 - X0) * k / (steps - 1)) for k in range(steps)]
        out.append(text((244, y, 240, 26), 'SQFoe_RowName(%d)' % i, 'label_parchment', 'left center'))
        out.append(text((484, y, 176, 26), 'SQFoe_RowValue(%d)' % i, 'label_parchment', 'right center'))
        out.append(framed(X0 - 2, y + 35, X1 - X0 + 4, 8, GROOVE))
        for k in range(steps - 1):
            out.append(fill((at[k], y + 36, at[k + 1] - at[k], 6), RED, 'SQFoe_BarShown(%d,%d)' % (i, k)))
        for k in range(steps):      # the game's own value, then the chosen one
            out.append(fill((at[k] - 1, y + 29, 2, 20), INK, 'SQFoe_OwnShown(%d,%d)' % (i, k)))
        for k in range(steps):
            out.append(framed(at[k] - 5, y + 29, 10, 20, RED, 'SQFoe_MarkShown(%d,%d)' % (i, k)))
        for k in range(steps):      # a click anywhere on the bar
            left = X0 - 8 if k == 0 else (at[k - 1] + at[k]) // 2
            right = X1 + 8 if k == steps - 1 else (at[k] + at[k + 1]) // 2
            out.append(item('button', (left, y + 26, right - left, 26), 'enabled "SQFoe_Shown()"',
                            'action "SQFoe_BarClick(%d,%d)"' % (i, k)))
        for x, sign, by in ((244, '-', -1), (638, '+', 1)):
            out.append(framed(x, y + 28, 22, 22, PAPER))
            out.append(button((x, y + 28, 22, 22), "'%s'" % sign, 'SQFoe_StepClick(%d,%d)' % (i, by)))
    out.append(text((244, 438, 416, 40), 'SQFoe_Note()', 'normal_parchment', 'left center'))
    return ''.join(out)


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', 'SadoEE', 'qol', 'SQOPT.menu')
    with open(path, encoding='utf-8', newline='') as f:
        raw = f.read()
    crlf = '\r\n' in raw
    menu = raw.replace('\r\n', '\n')
    if START in menu:
        head, rest = menu.split(START)
        menu = head + rest.split(END)[1]
    anchor = '\tlabel\n\t{\n\t\tarea 690 62 148 60\n'      # the help's title, after the page's own lines
    assert menu.count(anchor) == 1, 'SQOPT.menu: the help title was not found'
    menu = menu.replace(anchor, START + section() + END + anchor)
    with open(path, 'w', encoding='utf-8', newline='') as f:
        f.write(menu.replace('\n', '\r\n') if crlf else menu)


if __name__ == '__main__':
    main()
