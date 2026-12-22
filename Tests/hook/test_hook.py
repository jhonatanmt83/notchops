"""Runs the real hook script against a real Unix socket."""
import json
import os
import socket
import subprocess
import sys
import tempfile
import threading
import unittest

HOOK = os.path.join(os.path.dirname(__file__), "../../ClaudeIsland/Resources/notchops-state.py")
RULE = {"type": "addRules", "behavior": "allow", "destination": "localSettings",
        "rules": [{"toolName": "Bash", "ruleContent": "npm test"}]}


def run(payload, reply=None, serve=True):
    """Return (state received by the app, decision printed by the hook)."""
    with tempfile.TemporaryDirectory() as directory:
        path = os.path.join(directory, "s")
        received = []
        server = socket.socket(socket.AF_UNIX)
        server.bind(path)
        server.listen(1)
        server.settimeout(5)

        def accept():
            try:
                conn, _ = server.accept()
            except (TimeoutError, OSError):
                return
            received.append(json.loads(conn.recv(1 << 20)))
            if reply is not None:
                conn.sendall(json.dumps(reply).encode())
            conn.close()

        thread = threading.Thread(target=accept, daemon=True)
        if serve:
            thread.start()
        else:
            server.close()
        result = subprocess.run([sys.executable, HOOK], input=json.dumps(payload), text=True, timeout=10,
                                capture_output=True, env={**os.environ, "NOTCHOPS_SOCKET": path})
        if serve:
            thread.join(6)
            server.close()
        assert result.returncode == 0, result.stderr
        output = json.loads(result.stdout)["hookSpecificOutput"]["decision"] if result.stdout else None
        return (received[0] if received else None), output


def request(tool="Bash", tool_input=None, suggestions=None):
    return {"hook_event_name": "PermissionRequest", "session_id": "s", "tool_name": tool,
            "tool_input": tool_input or {"command": "npm test"}, "permission_suggestions": suggestions}


class HookTests(unittest.TestCase):
    def test_allow_once_adds_no_rule(self):
        state, decision = run(request(suggestions=[RULE]), {"decision": "allow"})
        self.assertEqual(state["always_label"], "Bash(npm test)")
        self.assertEqual(decision, {"behavior": "allow"})

    def test_always_applies_the_suggested_rule(self):
        _, decision = run(request(suggestions=[RULE]), {"decision": "allow", "always": True})
        self.assertEqual(decision, {"behavior": "allow", "updatedPermissions": [RULE]})

    def test_broad_modes_are_never_offered(self):
        for mode in ("auto", "dontAsk", "bypassPermissions"):
            state, decision = run(request(suggestions=[{"type": "setMode", "mode": mode, "destination": "session"}]),
                                  {"decision": "allow", "always": True})
            self.assertIsNone(state["always_label"])
            self.assertEqual(decision, {"behavior": "allow"})

    def test_accept_edits_is_offered_for_the_session(self):
        mode = {"type": "setMode", "mode": "acceptEdits", "destination": "session"}
        state, decision = run(request("Edit", suggestions=[mode]), {"decision": "allow", "always": True})
        self.assertEqual(state["always_label"], "all edits this session")
        self.assertEqual(decision["updatedPermissions"], [mode])

    def test_persistent_accept_edits_is_not_offered(self):
        mode = {"type": "setMode", "mode": "acceptEdits", "destination": "userSettings"}
        self.assertIsNone(run(request("Edit", suggestions=[mode]), {"decision": "allow"})[0]["always_label"])

    def test_directory_and_accept_edits_are_applied_together(self):
        both = [{"type": "addDirectories", "directories": ["/work"], "destination": "session"},
                {"type": "setMode", "mode": "acceptEdits", "destination": "session"}]
        state, decision = run(request(suggestions=both), {"decision": "allow", "always": True})
        self.assertEqual(state["always_label"], "/work, all edits this session")
        self.assertEqual(decision["updatedPermissions"], both)

    def test_answers_keep_the_original_questions(self):
        questions = {"questions": [{"question": "Which?", "options": [{"label": "A"}]}]}
        _, decision = run(request("AskUserQuestion", questions), {"decision": "allow", "answers": {"Which?": "A"}})
        self.assertEqual(decision["updatedInput"], {**questions, "answers": {"Which?": "A"}})

    def test_deny(self):
        _, decision = run(request(), {"decision": "deny", "reason": "no"})
        self.assertEqual(decision, {"behavior": "deny", "message": "no"})

    def test_app_quitting_or_missing_leaves_the_terminal_dialog(self):
        self.assertIsNone(run(request())[1])
        self.assertEqual(run(request(), serve=False), (None, None))

    def test_manual_compact_ends_idle_and_auto_continues(self):
        for trigger, status in (("manual", "waiting_for_input"), ("auto", "processing")):
            state, _ = run({"hook_event_name": "PostCompact", "session_id": "s", "trigger": trigger})
            self.assertEqual(state["status"], status)

    def test_session_start_after_compaction_is_distinct(self):
        for source, status in (("compact", "compacted"), ("startup", "waiting_for_input")):
            state, _ = run({"hook_event_name": "SessionStart", "session_id": "s", "source": source})
            self.assertEqual(state["status"], status)

    def test_forwards_transcript_and_agent(self):
        state, _ = run({"hook_event_name": "Stop", "session_id": "s", "transcript_path": "/t", "agent_id": "a"})
        self.assertEqual((state["status"], state["transcript_path"], state["agent_id"]), ("waiting_for_input", "/t", "a"))


if __name__ == "__main__":
    unittest.main()
