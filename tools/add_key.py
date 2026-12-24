"""Puts your API key into a finished IPA. Runs on your own computer: the cloud
build is public and never sees the key.

Usage: python add_key.py cloud.ipa Fruitgram.ipa key.txt
key.txt has one line: <api id>:<api hash>
"""
import sys
import zipfile

source, target, key_path = sys.argv[1:4]
key = open(key_path, encoding="utf-8").read().strip()
api_id, api_hash = key.split(":")
assert api_id.isdigit() and len(api_hash) == 32, "key.txt must be <api id>:<api hash>"
mixed = bytes(byte ^ ((0x5A + index * 31) & 0xFF) for index, byte in enumerate(key.encode()))

with zipfile.ZipFile(source) as old, zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as new:
    app = next(name for name in old.namelist() if name.count("/") == 2 and name.endswith("/Info.plist")).rsplit("/", 1)[0]
    for item in old.infolist():
        if item.filename != app + "/fg.dat":
            new.writestr(item, old.read(item))
    # Same access rights as the other files: on a phone the app runs as another
    # user than the one who installs it.
    entry = zipfile.ZipInfo(app + "/fg.dat", date_time=old.getinfo(app + "/Info.plist").date_time)
    entry.create_system = 3
    entry.external_attr = 0o100644 << 16
    entry.compress_type = zipfile.ZIP_DEFLATED
    new.writestr(entry, b"FGK1" + mixed)
print("key added to", app)
