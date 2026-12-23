#!/usr/bin/env python3
"""Prints why the app crashed: the reason and the calls of the crashed thread, from the reports that macOS writes.

Usage: print_crashes.py <folder with .ips files> [name of the app]
"""
import json
import pathlib
import sys


def describe(text):
    """The report as readable lines. An .ips file is one line of JSON, then a JSON document."""
    body = json.loads(text.split("\n", 1)[1])
    lines = [f"{body.get('procName')} at {body.get('captureTime')}"]
    exception, end = body.get("exception", {}), body.get("termination", {})
    lines.append("reason: " + ", ".join(str(x) for x in (exception.get("type"), exception.get("signal"), exception.get("subtype"),
                                                       end.get("indicator"), *end.get("reasons", [])) if x))
    # Messages of the Swift runtime, such as "Index out of range".
    for messages in body.get("asi", {}).values():
        lines += [f"message: {m.strip()}" for m in messages]
    images = body.get("usedImages", [])
    threads = body.get("threads", [])
    for i, thread in enumerate(threads):
        if not thread.get("triggered") and i != body.get("faultingThread"):
            continue
        lines.append(f"thread {i} {thread.get('name') or thread.get('queue') or ''}")
        for frame in thread.get("frames", [])[:30]:
            index = frame.get("imageIndex", -1)
            image = images[index].get("name", "?") if 0 <= index < len(images) else "?"
            where = f"{frame['symbol']} + {frame.get('symbolLocation', 0)}" if "symbol" in frame else hex(frame.get("imageOffset", 0))
            if "sourceFile" in frame:
                where += f" ({frame['sourceFile']}:{frame.get('sourceLine')})"
            lines.append(f"  {image}  {where}")
    return lines


def main():
    folder, app = pathlib.Path(sys.argv[1]).expanduser(), sys.argv[2] if len(sys.argv) > 2 else "VoxHarmony"
    reports = sorted(folder.glob(f"{app}*.ips"), key=lambda p: p.stat().st_mtime)
    for report in reports:
        try:
            print(f"== {report.name}", *describe(report.read_text(errors="replace")), sep="\n")
        except (ValueError, IndexError, AttributeError) as problem:
            print(f"== {report.name} cannot be read: {problem}")
    print(f"{len(reports)} crash report(s) of {app}")


if __name__ == "__main__":
    main()
