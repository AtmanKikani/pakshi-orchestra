"""Lists every pack folder in app/pubspec.yaml (Flutter asset folders are not recursive)."""
from pathlib import Path
import re

app = Path(__file__).resolve().parents[1] / "app"
dirs = sorted({p.parent.relative_to(app).as_posix() + "/" for p in (app / "assets" / "packs").rglob("*") if p.is_file()})
block = "  assets:\n" + "".join(f"    - {d}\n" for d in dirs)
spec = (app / "pubspec.yaml").read_text()
spec = re.sub(r"  assets:\n(?:    - .*\n)+", block, spec, count=1)
(app / "pubspec.yaml").write_text(spec)
print(f"{len(dirs)} asset folders listed")
