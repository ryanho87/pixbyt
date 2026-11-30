"""Disable the unused BaseTrigger serialization path in the pinned Airflow 2 package."""
import ast
import hashlib
from importlib.metadata import distribution
from pathlib import Path

dist = distribution("apache-airflow")
if dist.version != "2.11.2":
    raise SystemExit("Reassess the Bash-only policy for the new Airflow release")
path = Path(dist.locate_file("airflow/serialization/serialized_objects.py"))
raw = path.read_bytes()
if hashlib.sha256(raw).hexdigest() != "22da2ceb0353ed1016b697a20faed6a75af0f7d04ca329471611ba6e44e79084":
    raise SystemExit("The installed serializer differs from the reviewed upstream source")

source = raw.decode()
tree = ast.parse(source)
base = next(n for n in tree.body if isinstance(n, ast.ClassDef) and n.name == "BaseSerialization")
lines = source.splitlines(keepends=True)
guards = []
for name, condition in (
    ("serialize", "isinstance(var, BaseTrigger)"),
    ("deserialize", "type_ == DAT.BASE_TRIGGER"),
):
    method = next(n for n in base.body if isinstance(n, ast.FunctionDef) and n.name == name)
    matches = [n for n in ast.walk(method) if isinstance(n, ast.If) and ast.unparse(n.test) == condition]
    if len(matches) != 1:
        raise SystemExit(f"Expected one {name} branch in the reviewed Airflow version")
    body = matches[0].body
    guards.append((body[0].lineno - 1, body[-1].end_lineno))
for start, end in sorted(guards, reverse=True):
    lines[start:end] = ['            raise ValueError("Pixbyt disables BaseTrigger serialization for Bash-only DAGs")\n']
patched = "".join(lines)
compile(patched, str(path), "exec")
path.write_text(patched)
