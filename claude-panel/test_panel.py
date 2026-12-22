"""Run: python3 -I test_panel.py. Checks that one chat never gets two sessions."""
import importlib.machinery, importlib.util, os, sys
sys.dont_write_bytecode = True
loader = importlib.machinery.SourceFileLoader("panel", os.path.join(os.path.dirname(os.path.abspath(__file__)), "claude-panel"))
p = importlib.util.module_from_spec(importlib.util.spec_from_loader("panel", loader))
loader.exec_module(p)


def run(chat, rows, running, title=None):
    calls = []
    p.sessions = lambda: (rows, running)
    p.attach = lambda tmux: calls.append(("attach", tmux))
    p.start = lambda name, *args: calls.append(("start", name, *args))
    return p.open_chat(chat, "/w", title), calls


START = "starting, or needs an answer: open it"
assert run("A", [("t", "idle", "claude-1", "")], {"A": "claude-1"}) == (None, [("attach", "claude-1")])
assert run("A", [], {}) == (None, [("start", "claude-A", "/w", "--resume", "A")])
assert run("A", [("claude-A", "waiting", "claude-A", START)], {}) == (None, [("attach", "claude-A")])
message, calls = run("A", [("claude", "waiting", "claude", START)], {})
assert "still starting" in message and not calls
message, calls = run("A", [("t", "idle", None, "")], {"A": None})
assert "outside tmux" in message and not calls
# a session waiting for a permission answer is not a starting one
assert run("A", [("t", "waiting", "claude-2", "")], {"B": "claude-2"})[1] == [("start", "claude-A", "/w", "--resume", "A")]
# session named after A was switched to chat B
_, calls = run("A", [("t", "idle", "claude-A", "")], {"B": "claude-A"})
assert calls[0][0] == "start" and calls[0][1].startswith("claude-A-")
# the chat's title is passed to --remote-control, so the app keeps its name
assert run("A", [], {}, "promox shell") == (None, [("start", "claude-A", "/w", "promox shell", "--resume", "A")])
assert run("A", [], {}, "(no name)") == (None, [("start", "claude-A", "/w", "--resume", "A")])
print("ok")

# the viewer: only files named in the open chat, only inside the workspace
import tempfile
with tempfile.TemporaryDirectory() as d:
    p.WORK, p.CHATS = d + "/w", {d + "/p": d + "/w"}
    import json
    os.makedirs(d + "/w/images"); os.makedirs(d + "/p/A/subagents"); os.makedirs(d + "/p/B")
    for name in ("images/a.png", "notes.md", "b.md", "big.md"):
        open(f"{d}/w/{name}", "w").write("x")
    os.truncate(d + "/w/big.md", p.MAX_BYTES + 1)
    os.symlink("/etc/hostname", d + "/w/out.md")
    w = "/home/claude/workspace/"
    p.MENTION = p.re.compile(p.MENTION.pattern.replace(w, p.re.escape(d + "/w/")), p.re.I)
    open(d + "/p/A.jsonl", "w").write(f'{{"x": "see {d}/w/images/a.png, {d}/w/out.md {d}/w/big.md {d}/w/gone.md"}}')
    tool = lambda path, name="Write": json.dumps({"message": {"content": [{"type": "tool_use", "name": name, "input": {"file_path": path}}]}})
    # .md counts only when written or edited; A only reads b.md
    open(d + "/p/A/subagents/s.jsonl", "w").write(tool(d + "/w/notes.md", "Edit") + "\n" + tool(d + "/w/b.md", "Read"))
    open(d + "/p/B.jsonl", "w").write(tool(d + "/w/b.md") + "\n" + tool(d + "/w/big.md"))
    assert sorted(f["name"] for f in p.chat_files("A")) == ["images/a.png", "notes.md"]
    assert [f["name"] for f in p.chat_files("B")] == ["b.md"]
    p.out = lambda *cmd: "5 claude-1 9 claude-2\n" if cmd[1] == "list-clients" else ""
    p.sessions = lambda: ([("chat A", "idle", "claude-1", ""), ("chat B", "idle", "claude-2", "")], {"A": "claude-1", "B": "claude-2"})
    assert p.shown_chat() == ("B", "chat B")  # the window used last
    p.out = lambda *cmd: ""
    assert p.shown_chat() == (None, None)  # session list, no chat open
print("viewer ok")
