"""Applies the web-friendly import settings to baked hull textures (run after the first --import)."""
import re, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parents[1]
RULES = [('assets/ships/v3/*_albedo.png', 1, .88), ('assets/ships/v3/*_orm.png', 1, .85), ('assets/ships/v3/*_normal.png', 1, .92),
         ('assets/modules/**/*.png', 1, .90), ('assets/modules/*.webp', 1, .90), ('assets/campaign/space/sky-*.png', 1, .88), ('assets/campaign/space/planet-*.png', 1, .88), ('assets/hangar.webp', 1, .92),
         ('assets/nebula.png', 1, .70), ('assets/stars_*.png', 1, .70)]
n = 0
for pattern, mode, quality in RULES:
    for f in ROOT.glob(pattern):
        cfg = Path(str(f) + '.import')
        if not cfg.exists(): continue
        old = cfg.read_text(); s = re.sub(r'compress/mode=\d', 'compress/mode=%d' % mode, old); s = re.sub(r'compress/lossy_quality=[\d.]+', 'compress/lossy_quality=%s' % quality, s)
        if 'ships/v3' in pattern:
            s = s.replace('mipmaps/generate=false', 'mipmaps/generate=true')
            s = re.sub(r'detect_3d/compress_to=\d', 'detect_3d/compress_to=0', s)
        if s != old: cfg.write_text(s); n += 1
print('updated', n)
