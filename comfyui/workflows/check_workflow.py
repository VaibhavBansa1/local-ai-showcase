#!/usr/bin/env python
"""
check_workflow.py — validate ComfyUI API-format workflow JSON files against a
running ComfyUI server's /object_info.

Fetches /object_info exactly once, then for each workflow prints ONLY problems:
  - unknown class_type
  - unknown input name
  - missing required input
  - value not in an input's allowed list (this checks model filenames)
  - links to missing node ids (and output index out of range)

Referenced LoadImage files that are not in ComfyUI/input yet are reported as
NOTE lines (user assets to provide), never as problems.

Final line is "OK" when every workflow is clean, otherwise "FAILED (n problem(s))".

Usage:
    <venv python> check_workflow.py [workflow1.json workflow2.json ...]
With no arguments it checks every *.json next to this script.
Server URL from env COMFY_SERVER (default http://127.0.0.1:8188).
"""
import json
import os
import sys
import urllib.request

SERVER = os.environ.get("COMFY_SERVER", "http://127.0.0.1:8188")
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
COMPLEX = "__COMPLEX__"


def fetch_object_info():
    req = urllib.request.Request(SERVER + "/object_info")
    with urllib.request.urlopen(req, timeout=120) as resp:
        return json.load(resp)


def is_link(value):
    return (isinstance(value, list) and len(value) == 2
            and isinstance(value[0], (str, int)) and not isinstance(value[0], bool)
            and isinstance(value[1], int) and not isinstance(value[1], bool))


def allowed_options(spec_entry):
    """Return the option list for an input spec, or None if it has no list,
    or COMPLEX if the list exists but contains non-scalar (dynamic) options.
    Handles both spec shapes seen in object_info:
      - classic:  ["optA", "optB", {...}]
      - tagged:   ["COMBO", {"options": [...]}]
                  ["COMFY_DYNAMICCOMBO_V3", {"options": [{"key": ...}, ...]}]
                  {"options": [...]}
    """
    opts = None
    if isinstance(spec_entry, list):
        if (len(spec_entry) >= 2 and isinstance(spec_entry[1], dict)
                and spec_entry[0] in ("COMBO", "COMFY_DYNAMICCOMBO_V3")):
            opts = spec_entry[1].get("options")
        elif len(spec_entry) > 0 and isinstance(spec_entry[0], list):
            opts = spec_entry[0]
    elif isinstance(spec_entry, dict):
        if "options" in spec_entry:
            opts = spec_entry["options"]
    if opts is None:
        return None
    # DynamicCombo V3: options are dicts with a "key" — validate against the keys.
    if opts and all(isinstance(o, dict) and "key" in o for o in opts):
        opts = [o["key"] for o in opts]
    if all(isinstance(o, (str, int, float, bool)) or o is None for o in opts):
        return opts
    return COMPLEX


def check_workflow(path, object_info):
    """Return (problems, notes) for one workflow file."""
    name = os.path.basename(path)
    problems = []
    notes = []
    try:
        with open(path, "r", encoding="utf-8") as f:
            wf = json.load(f)
    except Exception as e:
        return [f"{name}: cannot parse JSON: {e}"], notes

    if not isinstance(wf, dict):
        return [f"{name}: top level must be an object (node map)"], notes

    for node_id, node in wf.items():
        where = f"{name} node {node_id}"
        if not isinstance(node, dict) or "class_type" not in node:
            problems.append(f"{where}: not an object with class_type")
            continue
        ct = node["class_type"]
        spec = object_info.get(ct)
        if spec is None:
            problems.append(f"{where}: unknown class_type '{ct}'")
            continue
        inputs = node.get("inputs", {})
        if not isinstance(inputs, dict):
            problems.append(f"{where} ({ct}): inputs is not an object")
            continue
        io_spec = spec.get("input", {}) or {}
        required = io_spec.get("required", {}) or {}
        optional = io_spec.get("optional", {}) or {}
        hidden = io_spec.get("hidden", {}) or {}

        # unknown input names
        for iname in inputs:
            if iname not in required and iname not in optional and iname not in hidden:
                problems.append(f"{where} ({ct}): unknown input name '{iname}'")

        # missing required inputs
        for iname in required:
            if iname not in inputs:
                problems.append(f"{where} ({ct}): missing required input '{iname}'")

        # values vs allowed lists, and links
        for iname, val in inputs.items():
            if is_link(val):
                target = str(val[0])
                if target not in wf:
                    problems.append(
                        f"{where} ({ct}): input '{iname}' links to missing node id '{target}'")
                    continue
                tnode = wf[target]
                if isinstance(tnode, dict) and "class_type" in tnode:
                    tspec = object_info.get(tnode["class_type"])
                    if tspec is not None:
                        outs = tspec.get("output") or []
                        if (isinstance(outs, list)
                                and not (0 <= val[1] < len(outs))):
                            problems.append(
                                f"{where} ({ct}): input '{iname}' links to output index "
                                f"{val[1]} of node {target}, which has {len(outs)} output(s)")
                continue
            entry = required.get(iname, optional.get(iname))
            opts = allowed_options(entry)
            if opts is None or opts == COMPLEX:
                continue
            if isinstance(val, list):
                continue  # links handled above
            if val not in opts:
                if ct == "LoadImage" and iname == "image":
                    notes.append(
                        f"{where} ({ct}): image '{val}' is not in ComfyUI/input yet — "
                        f"provide the file before running (structure is otherwise fine)")
                else:
                    problems.append(
                        f"{where} ({ct}): value {val!r} for input '{iname}' is not in "
                        f"the allowed list ({len(opts)} options)")

    return problems, notes


def main():
    files = sys.argv[1:]
    if not files:
        files = sorted(os.path.join(SCRIPT_DIR, f)
                       for f in os.listdir(SCRIPT_DIR) if f.endswith(".json"))
    if not files:
        print("FAILED: no workflow JSON files given or found next to this script")
        return 1

    try:
        object_info = fetch_object_info()
    except Exception as e:
        print(f"FAILED: could not fetch /object_info from {SERVER}: {e}")
        return 1

    total = 0
    for path in files:
        problems, notes = check_workflow(path, object_info)
        for p in problems:
            print("PROBLEM", p)
        for n in notes:
            print("NOTE", n)
        total += len(problems)

    if total:
        print(f"FAILED ({total} problem(s))")
        return 1
    print("OK")
    return 0


if __name__ == "__main__":
    sys.exit(main())
