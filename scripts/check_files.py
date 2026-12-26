#!/usr/bin/env python3
"""Reads the files that the core tests have written with programs that the app does not use (E08).

Usage: check_files.py <folder>      The folder comes from ScoreTests, run with SCORE_OUT.
"""
import pathlib
import sys
import zipfile

import mido
import music21
from lxml import etree

SCHEMAS = pathlib.Path(__file__).with_name("schemas")


def problems(folder):
    texts = sorted(folder.glob("*.txt"), key=lambda p: int(p.stem))
    if len(texts) < 10:
        yield f"only {len(texts)} songs were written"
    for text in texts:
        first, second = text.read_text().split("\n")[:2]
        lead, (fifths, beats, parts) = [int(n) for n in first.split()], map(int, second.split())
        name = text.stem

        paper = music21.converter.parse(text.with_suffix(".musicxml"))
        voice = paper.parts[0]
        plain = [n for n in voice.stripTies().flatten().notes if not isinstance(n, music21.harmony.ChordSymbol)]
        signs = list(voice.flatten().getElementsByClass("ChordSymbol"))
        if [n.pitch.midi for n in plain] != lead:
            yield f"{name}.musicxml: the lead has other notes"
        if voice.flatten().getElementsByClass("KeySignature")[0].sharps != fifths:
            yield f"{name}.musicxml: another key"
        if voice.flatten().getElementsByClass("TimeSignature")[0].numerator != beats:
            yield f"{name}.musicxml: another metre"
        if len(paper.parts) < parts:
            yield f"{name}.musicxml: {len(paper.parts)} parts instead of {parts}"
        if sum(1 for n in voice.flatten().notes if n.lyric) != len(lead):
            yield f"{name}.musicxml: a note without its syllable"
        if not signs:
            yield f"{name}.musicxml: no chord symbols"
        if any(abs(bar.duration.quarterLength - beats) > 1e-6 for part in paper.parts for bar in part.getElementsByClass("Measure")):
            yield f"{name}.musicxml: a bar that is not full"

        midi = mido.MidiFile(text.with_suffix(".mid"))
        if [m.note for m in midi.tracks[1] if m.type == "note_on" and m.velocity > 0] != lead:
            yield f"{name}.mid: the lead has other notes"
        kinds = [m.type for m in midi.tracks[0]]
        if kinds.count("key_signature") != 1 or "marker" not in kinds or "set_tempo" not in kinds:
            yield f"{name}.mid: key, chords or tempo are missing"

    with zipfile.ZipFile(folder / "song.dawproject") as project:
        if project.testzip():
            yield "song.dawproject: a damaged part"
        for schema, part in (("Project.xsd", "project.xml"), ("MetaData.xsd", "metadata.xml")):
            rules, document = etree.XMLSchema(etree.parse(SCHEMAS / schema)), etree.fromstring(project.read(part))
            if not rules.validate(document):
                yield f"{part}: {rules.error_log.last_error}"
            for file in document.iter("File"):
                if file.get("path") not in project.namelist():
                    yield f"{part}: {file.get('path')} is not in the project"


if __name__ == "__main__":
    found = list(problems(pathlib.Path(sys.argv[1])))
    print("\n".join("error: " + line for line in found) if found else "music21, mido and the published schemas accept every file.")
    sys.exit(1 if found else 0)
