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
