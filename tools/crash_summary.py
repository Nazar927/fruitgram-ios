"""Prints the important part of an .ips crash report."""
import json
import sys

text = open(sys.argv[1], encoding="utf-8", errors="replace").read()
try:
    body = json.loads(text.split("\n", 1)[1])
except Exception as error:
    print("not readable:", error, text[:300])
    sys.exit()
print("--- crash report:", sys.argv[1].split("/")[-1])
print("process:", body.get("procName"), "| exception:", body.get("exception"), "| termination:", body.get("termination"))
for name, notes in (body.get("asi") or {}).items():
    print("message from", name, ":", *[str(note)[:600] for note in notes])
images = body.get("usedImages", [])


def show(frames, limit):
    for frame in frames[:limit]:
        image = images[frame["imageIndex"]] if frame.get("imageIndex", -1) < len(images) else {}
        print("  ", image.get("name"), hex(frame.get("imageOffset", 0)), frame.get("symbol", ""), "+", frame.get("symbolLocation", ""))


if body.get("lastExceptionBacktrace"):
    print("exception thrown at:")
    show(body["lastExceptionBacktrace"], 24)
for index, thread in enumerate(body.get("threads", [])):
    if thread.get("triggered"):
        print("crashed thread", index, thread.get("name") or thread.get("queue") or "")
        show(thread.get("frames", []), 30)
