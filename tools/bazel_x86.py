"""versions.json has the checksum of Bazel for Apple Silicon only. On an Intel
Mac: downloads the Intel one and writes down its checksum. Run in telegram-ios."""
import hashlib
import json
import urllib.request
from pathlib import Path

saved = Path("/tmp/bazel-x86-checksum")
versions = json.load(open("versions.json"))
version = versions["bazel"].split(":")[0]
if saved.exists():
    versions["bazel"] = saved.read_text()
    json.dump(versions, open("versions.json", "w"))
    raise SystemExit(0)
url = f"https://github.com/bazelbuild/bazel/releases/download/{version}/bazel-{version}-darwin-x86_64"
for attempt in range(5):
    try:
        data = urllib.request.urlopen(url, timeout=120).read()
        break
    except OSError as error:
        print("bazel:", error)
else:
    raise SystemExit("bazel was not downloaded")
versions["bazel"] = version + ":" + hashlib.sha256(data).hexdigest()
saved.write_text(versions["bazel"])
json.dump(versions, open("versions.json", "w"))
print("bazel x86_64:", versions["bazel"])
