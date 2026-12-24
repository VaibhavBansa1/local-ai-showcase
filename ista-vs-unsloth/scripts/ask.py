import json, sys, time, urllib.request, pathlib
# usage: ask.py <prompt_file> <out_md> <label>
p, out, label = sys.argv[1], sys.argv[2], sys.argv[3]
body = {"model": "qwen4-35b", "messages": [{"role": "user", "content": pathlib.Path(p).read_text(encoding="utf-8")}],
        "max_tokens": 32000, "stream": False}
req = urllib.request.Request("http://127.0.0.1:8080/v1/chat/completions", json.dumps(body).encode(), {"Content-Type": "application/json"})
t0 = time.time(); r = json.load(urllib.request.urlopen(req, timeout=3600)); wall = time.time() - t0
m = r["choices"][0]["message"]; tm = r.get("timings", {})
pathlib.Path(out).write_text(m.get("content") or "", encoding="utf-8")
row = {"label": label, "prompt": pathlib.Path(p).stem, "wall_s": round(wall, 1), "finish": r["choices"][0].get("finish_reason"),
       "completion_tokens": r.get("usage", {}).get("completion_tokens"), "gen_tok_s": round(tm.get("predicted_per_second", 0), 1),
       "prompt_tok_s": round(tm.get("prompt_per_second", 0), 1), "reasoning_chars": len(m.get("reasoning_content") or "")}
with open(pathlib.Path(out).parent.parent / "runs.jsonl", "a", encoding="utf-8") as f: f.write(json.dumps(row) + "\n")
print(row)
