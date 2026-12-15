"""Generate the original synthetic test sample; no external media."""
from pathlib import Path
import math
import struct
import wave


def generate(path):
    rate = 22050
    seconds = 60
    notes = (261.626, 329.628, 391.995, 329.628, 293.665, 349.228, 440.0, 349.228)
    frames = bytearray()
    for i in range(rate * seconds):
        t = i / rate
        beat = int(t / 0.75)
        local = t - beat * 0.75
        envelope = min(1.0, local / 0.045, max(0.0, (0.75 - local) / 0.12))
        freq = notes[beat % len(notes)]
        x = (0.12 * math.sin(2 * math.pi * freq * local) +
             0.025 * math.sin(4 * math.pi * freq * local)) * envelope
        frames.extend(struct.pack('<h', int(x * 32767)))
    with wave.open(str(path), 'wb') as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(rate)
        out.writeframes(frames)


if __name__ == '__main__':
    generate(Path(__file__).resolve().parents[1] / 'audio' / 'diagnostic.wav')
