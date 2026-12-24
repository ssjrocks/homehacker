#!/usr/bin/env python3
"""Makes a small library index with two made-up Arduino libraries, already "downloaded", so that the
library manager can be tested without the internet: tools/make_test_libraries.py FOLDER"""
import hashlib, io, json, os, pathlib, sys, zipfile

root = pathlib.Path(sys.argv[1])
real = pathlib.Path.home() / ".arduino15"
LIBS = [
    ("Maker Timer", "1.2.0", "Tells when it is time again.", [], {
        "src/MakerTimer.h": "#pragma once\n#include <Arduino.h>\nstruct MakerTimer {\n  unsigned long next = 0;\n"
        "  bool every(unsigned long ms) {\n    if (millis() < next) return false;\n    next = millis() + ms;\n    return true;\n  }\n};\n",
    }),
    ("Maker Blinker", "2.0.1", "Blinks an LED without waiting.", ["Maker Timer"], {
        "src/MakerBlinker.h": "#pragma once\n#include <MakerTimer.h>\nstruct MakerBlinker {\n  int pin;\n  MakerTimer timer;\n"
        "  void begin() { pinMode(pin, OUTPUT); }\n  void run(int ms) { if (timer.every(ms)) digitalWrite(pin, !digitalRead(pin)); }\n};\n",
        "examples/Fast/Blink_Fast/Blink_Fast.ino": '#include <MakerBlinker.h>\n#include "speed.h"\n\nMakerBlinker blinker{LED_BUILTIN};\n\n'
        'void setup() {\n  Serial.begin(115200);\n  blinker.begin();\n  Serial.println("blinking");\n}\n\nvoid loop() {\n  blinker.run(SPEED);\n  delay(1);\n}\n',
        "examples/Fast/Blink_Fast/speed.h": "const int SPEED = 100;\n",
    }),
    ("Blinds Motor", "0.3.0", "Something else that has blin in its name.", [], {"src/Blinds.h": "#pragma once\n"}),
]
data, dl = root / "data", root / "downloads" / "libraries"
data.mkdir(parents=True, exist_ok=True)
dl.mkdir(parents=True, exist_ok=True)
index = []
for name, version, sentence, needs, files in LIBS:
    base = f"{name.replace(' ', '_')}-{version}"
    header = next(iter(files)).split("/")[-1]
    props = {"name": name, "version": version, "author": "Homehacker", "maintainer": "Homehacker", "sentence": sentence,
             "paragraph": "", "url": "http://example.invalid/", "category": "Other", "architectures": "*", "depends": ",".join(needs)}
    raw = io.BytesIO()
    with zipfile.ZipFile(raw, "w") as z:
        z.writestr(f"{base}/library.properties", "".join(f"{k}={v}\n" for k, v in props.items()))
        for path, text in files.items():
            z.writestr(f"{base}/{path}", text)
    (dl / f"{base}.zip").write_bytes(raw.getvalue())
    index.append({
        "name": name, "version": version, "author": "Homehacker", "maintainer": "Homehacker", "sentence": sentence,
        "website": "http://example.invalid/", "category": "Other", "architectures": ["*"], "types": ["Contributed"],
        "providesIncludes": [header], "dependencies": [{"name": n} for n in needs],
        "url": f"http://example.invalid/{base}.zip", "archiveFileName": f"{base}.zip", "size": len(raw.getvalue()),
        "checksum": "SHA-256:" + hashlib.sha256(raw.getvalue()).hexdigest(),
    })
(data / "library_index.json").write_text(json.dumps({"libraries": index}))
# The compilers are the real ones.
for f in ["packages", "package_index.json", "package_index.json.sig", "package_esp32_index.json"]:
    if not (data / f).is_symlink():
        os.symlink(real / f, data / f)
