"""Writes a sample notes.json for trial runs: python3 make_sample_notes.py <folder>.

Run the app against it with JOTT_DATA_DIR=<folder> so real notes are never touched.
"""
import json
import os
import sys
import uuid

TEXT = """# Garden plan

## Spring
- Clear the raised beds and turn the compost before the last frost
- Order seeds: tomatoes, basil, runner beans and a few sunflowers
- Fix the water butt, the tap has been dripping since autumn

// remember to measure the shed first
### Later
#### Nothing special, just a deeper heading

- [ ] unchecked task with **bold** and *italic* words
- [x] done task with a `code` bit
1. first has ~~struck~~ and __under__ text
2. second

> a quoted line, see https://example.com/page

---

```
let x = 1
```
"""

folder = sys.argv[1]
os.makedirs(folder, exist_ok=True)
now = "2026-01-01T12:00:00Z"
notes = [
    {"id": str(uuid.uuid4()).upper(), "text": "first note\n", "created": now, "modified": now},
    {"id": str(uuid.uuid4()).upper(), "text": TEXT, "created": now, "modified": now},
]
with open(os.path.join(folder, "notes.json"), "w") as handle:
    json.dump({"version": 1, "currentID": notes[1]["id"], "notes": notes}, handle)
