"""Baloo 2 ships a 1.6x line height (ascent 1078 / descent -524). The designs use about 1.2.
Sets hhea + OS/2 typo ascent/descent to 900/-300 (caps stay centred in the line box). Run once:
python -I Scripts/tighten-fonts.py Resources/fonts/*.ttf"""
import sys
from fontTools.ttLib import TTFont
for path in sys.argv[1:]:
    font = TTFont(path)
    hhea, os2 = font['hhea'], font['OS/2']
    hhea.ascent, hhea.descent, hhea.lineGap = 900, -300, 0
    os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap = 900, -300, 0
    os2.fsSelection |= 1 << 7  # USE_TYPO_METRICS
    font.save(path)
    print(path, 'ok')
