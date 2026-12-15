#!/usr/bin/env python3
"""Render the selected DeejayFish SVG into Sailfish launcher sizes (optional CairoSVG)."""
from pathlib import Path
import cairosvg

root = Path(__file__).resolve().parents[1]
source = root / 'branding' / 'deejayfish.svg'
for size in (86, 108, 128, 172):
    directory = root / 'icons' / f'{size}x{size}'
    directory.mkdir(parents=True, exist_ok=True)
    cairosvg.svg2png(url=str(source), write_to=str(directory / 'harbour-deejayfish.png'),
                     output_width=size, output_height=size)
