#!/usr/bin/env python3
"""Render the selected Newuser Deejay D SVG into Sailfish launcher and cover sizes (optional CairoSVG)."""
from pathlib import Path
from shutil import copyfile
import cairosvg

root = Path(__file__).resolve().parents[1]
source = root / 'branding' / 'deejayfish.svg'
for size in (86, 108, 128, 172):
    directory = root / 'icons' / f'{size}x{size}'
    directory.mkdir(parents=True, exist_ok=True)
    cairosvg.svg2png(url=str(source), write_to=str(directory / 'harbour-deejayfish.png'),
                     output_width=size, output_height=size)

copyfile(root / 'icons' / '172x172' / 'harbour-deejayfish.png',
         root / 'qml' / 'assets' / 'deejayfish.png')
