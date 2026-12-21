"""Select export targets once, then reconcile only their current run's results."""

import json
import re
import sys
import tempfile
from pathlib import Path
from urllib.parse import quote, urlsplit

PNG_HEADER = b"\x89PNG\r\n\x1a\n"
OUTPUT_SUFFIX = "@2x"


def select_nodes(payload, file_key):
    if not re.fullmatch(r"[a-zA-Z0-9_-]+", file_key):
        raise ValueError("invalid file key")
    legacy = isinstance(payload, list)
    nodes = payload if legacy else payload.get("nodes")
    if not isinstance(nodes, list):
        raise ValueError("missing nodes")
    if not legacy and (payload.get("source") or {}).get("fileKey") not in (None, "", file_key):
        raise ValueError("file key mismatch")

    selected = {}
    names = set()
    for node in nodes:
        export = node if legacy else node.get("export") or {}
        if not legacy and export.get("selected") is not True:
            continue
        node_id = node["id"]
        name = export.get("name" if legacy else "fileName", "")
        if not isinstance(node_id, str) or not node_id.strip() or "," in node_id:
            raise ValueError("invalid node id")
        if not re.fullmatch(r"[a-z0-9][a-z0-9-]*", name):
            raise ValueError("invalid file name")
        if not legacy and (export.get("format", "png") != "png" or export.get("scale", 2) != 2):
            raise ValueError("only PNG at scale 2 is supported")
        if node_id in selected or name in names:
            raise ValueError("duplicate node or output name")
        names.add(name)
        selected[node_id] = name
    if not selected:
        raise ValueError("no selected nodes")
    return selected


def prepare(work, input_path, file_key):
    payload = json.loads(input_path.read_text(encoding="utf-8"))
    selected = select_nodes(payload, file_key)
    snapshot = {"payload": payload, "selected": selected}
    (work / "selection.json").write_text(json.dumps(snapshot), encoding="utf-8")
    print(",".join(quote(node_id, safe="") for node_id in selected))


def list_downloads(work, selected):
    response = json.loads((work / "api.json").read_text(encoding="utf-8"))
    images = response.get("images")
    if response.get("err") or not isinstance(images, dict):
        raise ValueError("invalid image response")
    # Use the request as the allowlist. The server may omit IDs or return extra ones.
    for node_id, name in selected.items():
        url = images.get(node_id) or ""
        try:
            parts = urlsplit(url)
        except ValueError:
            print(f"{name}\t__NULL__")
            continue
        if parts.scheme != "https" or not parts.hostname or parts.username or re.search(r"[\s\x00-\x1f]", url):
            url = "__NULL__"
        print(f"{name}\t{url}")


def update_manifest(input_path, payload, records, failures, timestamp):
    if input_path.is_symlink() or json.loads(input_path.read_text(encoding="utf-8")) != payload:
        raise ValueError("input file changed")
    for node in payload["nodes"]:
        export = node.get("export") or {}
        if export.get("selected") is not True:
            continue
        name = export["fileName"]
        record = records.get(name)
        export.update(format="png", scale=2, lastExportedAt=timestamp)
        export["outputPath"] = record["path"] if record else ""
        export["status"] = "failed" if name in failures or not record else "exported"
        export["error"] = failures.get(name, "" if record else "missing_output")
    payload["generatedAt"] = timestamp
    # Do not truncate the caller's manifest if serialization or the last write fails.
    with tempfile.NamedTemporaryFile(dir=input_path.parent, delete=False) as temp:
        path = Path(temp.name)
    try:
        path.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        path.chmod(input_path.stat().st_mode & 0o777)
        path.replace(input_path)
    finally:
        path.unlink(missing_ok=True)


def publish_files(work, output, names, failures):
    records = {}
    for name in names:
        suffix = ".svg" if failures.get(name) == "svg_convert" else ".png"
        source = work / (name + OUTPUT_SUFFIX + suffix)
        if name in failures and suffix != ".svg":
            continue
        if not source.is_file() or source.is_symlink():
            failures[name] = "missing_output"
            continue
        if suffix == ".png":
            with source.open("rb") as image:
                if image.read(8) != PNG_HEADER:
                    failures[name] = "unknown_format"
                    continue
        target = output / source.name
        source.replace(target)
        records[name] = {"file": target.name, "path": str(target), "size": target.stat().st_size, "format": suffix[1:]}
    return records


def finish(work, snapshot, args):
    input_name, output, failed, timestamp, converted, compressed = args
    payload, selected = snapshot["payload"], snapshot["selected"]
    failures = dict(token.rstrip(")").split("(", 1) for token in failed.split())
    records = publish_files(work, Path(output), selected.values(), failures)
    mode = "legacy_manifest" if isinstance(payload, list) else "nodes_json"
    if mode == "nodes_json":
        update_manifest(Path(input_name), payload, records, failures, timestamp)
    result = {
        "input": {"path": input_name, "mode": mode},
        "total": len(selected),
        "saved": sum(record["format"] == "png" for record in records.values()),
        "converted": int(converted),
        "compressed": int(compressed),
        "failed": " ".join(f"{name}({reason})" for name, reason in failures.items()),
        "files": list(records.values()),
    }
    print(json.dumps(result, indent=2))


def main():
    action, work_name, *args = sys.argv[1:]
    work = Path(work_name)
    if action == "prepare":
        prepare(work, Path(args[0]), args[1])
        return
    snapshot = json.loads((work / "selection.json").read_text(encoding="utf-8"))
    if action == "downloads":
        list_downloads(work, snapshot["selected"])
    elif action == "finish":
        finish(work, snapshot, args)
    else:
        raise ValueError("unknown action")


if __name__ == "__main__":
    try:
        main()
    except (AttributeError, KeyError, OSError, TypeError, ValueError) as error:
        # A response or manifest may contain signed URLs. Do not echo untrusted data.
        reason = str(error) if type(error) is ValueError and len(error.args) == 1 else type(error).__name__
        print(json.dumps({"error": f"export manifest: {reason}"}), file=sys.stderr)
        sys.exit(2)
