#!/usr/bin/env python3
"""Targeted OneDrive item purge through ms-365-mcp-server's graph-batch tool.

This is intentionally narrow: it permanently deletes one explicitly identified
item/path. It never empties the recycle bin and never prints file contents.
Authentication uses the existing ms-365-mcp-server token cache; sign in first
with the server/device-code flow documented in SKILL.md.
"""
from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import threading
import queue
import time
from typing import Any, Dict, Optional

USER = os.environ.get("USER") or os.environ.get("USERNAME") or "tbaltzakis"


def _node_index_paths() -> tuple[str, str]:
    if os.name == "nt":
        node = r"C:\Program Files\nodejs\node.exe"
        index = rf"C:\Users\{USER}\AppData\Roaming\npm\node_modules\@softeria\ms-365-mcp-server\dist\index.js"
        return node, index
    # WSL: the executable is addressed through /mnt/c, but the script argument
    # must remain a Windows path because node.exe is a Windows process.
    win_user = os.environ.get("WIN_USER", "tbaltzakis")
    node = "/mnt/c/Program Files/nodejs/node.exe"
    index = rf"C:\Users\{win_user}\AppData\Roaming\npm\node_modules\@softeria\ms-365-mcp-server\dist\index.js"
    return node, index


class Ms365Mcp:
    def __init__(self, timeout: int = 60):
        node, index = _node_index_paths()
        env = os.environ.copy()
        env["MS365_MCP_TENANT_ID"] = os.environ.get("MS365_MCP_TENANT_ID", "consumers")
        self.proc = subprocess.Popen(
            [node, index, "--enabled-tools", "^(graph-batch|verify-login)$"],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            bufsize=1,
            env=env,
        )
        self.timeout = timeout
        self._next_id = 0
        self.stderr_lines: "queue.Queue[str]" = queue.Queue()
        self.stdout_lines: "queue.Queue[str]" = queue.Queue()
        threading.Thread(target=self._read_stderr, daemon=True).start()
        threading.Thread(target=self._read_stdout, daemon=True).start()
        self._initialize()

    def _read_stderr(self) -> None:
        assert self.proc.stderr is not None
        for line in self.proc.stderr:
            self.stderr_lines.put(line.rstrip())

    def _read_stdout(self) -> None:
        assert self.proc.stdout is not None
        for line in self.proc.stdout:
            self.stdout_lines.put(line.rstrip())

    def _send(self, method: str, params: Optional[Dict[str, Any]] = None, notify: bool = False) -> Optional[int]:
        assert self.proc.stdin is not None
        msg: Dict[str, Any] = {"jsonrpc": "2.0", "method": method}
        if params is not None:
            msg["params"] = params
        expected = None
        if not notify:
            self._next_id += 1
            msg["id"] = self._next_id
            expected = self._next_id
        self.proc.stdin.write(json.dumps(msg, separators=(",", ":")) + "\n")
        self.proc.stdin.flush()
        return expected

    def _read_reply(self, expected: int) -> Dict[str, Any]:
        deadline = time.time() + self.timeout
        while time.time() < deadline:
            remaining = max(0.1, deadline - time.time())
            try:
                line = self.stdout_lines.get(timeout=remaining)
            except queue.Empty:
                break
            if not line:
                stderr = ""
                try:
                    stderr = self.stderr_lines.get_nowait()
                except queue.Empty:
                    pass
                raise RuntimeError(f"ms-365 MCP server stdout closed; stderr={stderr!r}")
            try:
                msg = json.loads(line)
            except json.JSONDecodeError:
                continue
            if msg.get("id") == expected:
                return msg
        raise TimeoutError(f"timed out waiting for MCP reply id {expected}")

    def _initialize(self) -> None:
        rid = self._send(
            "initialize",
            {
                "protocolVersion": "2024-11-05",
                "capabilities": {},
                "clientInfo": {"name": "targeted-onedrive-purge", "version": "1.0"},
            },
        )
        assert rid is not None
        reply = self._read_reply(rid)
        if "error" in reply:
            raise RuntimeError(reply["error"])
        self._send("notifications/initialized", {}, notify=True)

    def call(self, name: str, arguments: Dict[str, Any]) -> Dict[str, Any]:
        rid = self._send("tools/call", {"name": name, "arguments": arguments})
        assert rid is not None
        reply = self._read_reply(rid)
        if "error" in reply:
            raise RuntimeError(reply["error"])
        return reply.get("result", reply)

    def close(self) -> None:
        try:
            self.proc.kill()
        except Exception:
            pass

    def __enter__(self) -> "Ms365Mcp":
        return self

    def __exit__(self, *_: object) -> None:
        self.close()


def extract_payload(result: Dict[str, Any]) -> Any:
    """Extract the JSON payload from an MCP tool result, tolerating shape drift."""
    content = result.get("content") or []
    texts = [c.get("text", "") for c in content if isinstance(c, dict) and c.get("type") == "text"]
    if not texts:
        return result
    text = "\n".join(texts).strip()
    try:
        return json.loads(text)
    except json.JSONDecodeError:
        return text


def batch(client: Ms365Mcp, requests: list[Dict[str, Any]], confirm: bool = False) -> Dict[str, Any]:
    args: Dict[str, Any] = {"body": {"requests": requests}}
    if confirm:
        args["confirm"] = True
    payload = extract_payload(client.call("graph-batch", args))
    if isinstance(payload, dict) and "responses" in payload:
        return {str(r.get("id")): r for r in payload["responses"]}
    if isinstance(payload, dict):
        return payload
    raise RuntimeError(f"unexpected graph-batch payload: {payload!r}")


def one_line_status(label: str, response: Dict[str, Any]) -> str:
    body = response.get("body")
    bits = [f"{label}: HTTP {response.get('status')}"]
    if isinstance(body, dict):
        for key in ("id", "name", "error"):
            if key in body:
                bits.append(f"{key}={body[key]!r}")
    return "; ".join(bits)


def main() -> int:
    ap = argparse.ArgumentParser(description="Permanently delete one explicitly identified OneDrive item.")
    ap.add_argument("--path", help="OneDrive path, e.g. 'Micrososft recovery key/recovery_key.pdf'")
    ap.add_argument("--item-id", help="Graph driveItem id for a live/restored item")
    ap.add_argument("--recycle-item-id", help="Known recycle-bin item id. It is restored momentarily, then permanently deleted.")
    ap.add_argument("--yes", action="store_true", help="Required. Confirms permanent deletion of exactly this item.")
    ap.add_argument("--verify-login-only", action="store_true", help="Only verify that ms-365-mcp-server is authenticated.")
    ap.add_argument("--timeout", type=int, default=60, help="per-MCP-call timeout in seconds")
    args = ap.parse_args()

    if not args.verify_login_only and not args.yes:
        ap.error("--yes is required for permanent deletion")
    if not args.verify_login_only and not (args.path or args.item_id or args.recycle_item_id):
        ap.error("provide --path, --item-id, or --recycle-item-id")

    with Ms365Mcp(timeout=args.timeout) as client:
        verification = extract_payload(client.call("verify-login", {}))
        print(f"auth: {verification}")
        if args.verify_login_only:
            return 0

        drive_resp = batch(client, [{"id": "drive", "method": "GET", "url": "/me/drive?$select=id,driveType"}])["drive"]
        print(one_line_status("drive", drive_resp))
        drive_id = (drive_resp.get("body") or {}).get("id")
        if not drive_id:
            raise RuntimeError("could not resolve OneDrive drive id")

        target_id = args.item_id
        target_status = None
        if args.path:
            encoded = args.path.strip("/")
            target_resp = batch(client, [{"id": "target", "method": "GET", "url": f"/me/drive/root:/{encoded}"}])["target"]
            target_status = target_resp.get("status")
            print(one_line_status("path lookup", target_resp))
            if target_status == 200:
                target_id = (target_resp.get("body") or {}).get("id")

        if args.recycle_item_id:
            # Microsoft Graph permanentDelete cannot act directly on a recycle-bin
            # item in OneDrive Personal. Restore that exact item first, then purge it.
            restore_req = [{
                "id": "restore",
                "method": "POST",
                "url": f"/drives/{drive_id}/items/{args.recycle_item_id}/restore",
                "body": {},
            }]
            restore_resp = batch(client, restore_req, confirm=True)["restore"]
            print(one_line_status("recycle restore", restore_resp))
            if restore_resp.get("status") not in (200, 201):
                raise RuntimeError("restore of exact recycle-bin item failed; refusing to continue")
            target_id = (restore_resp.get("body") or {}).get("id") or args.recycle_item_id

        if not target_id:
            if target_status == 404:
                print("target already absent at path; no permanent delete needed")
                return 0
            raise RuntimeError("could not resolve target item id; use --item-id or --recycle-item-id")

        purge_resp = batch(client, [{
            "id": "purge",
            "method": "POST",
            "url": f"/drives/{drive_id}/items/{target_id}/permanentDelete",
        }], confirm=True)["purge"]
        print(one_line_status("permanentDelete", purge_resp))
        if purge_resp.get("status") not in (200, 204):
            raise RuntimeError("permanentDelete failed")

        if args.path:
            encoded = args.path.strip("/")
            verify_resp = batch(client, [{"id": "verify", "method": "GET", "url": f"/me/drive/root:/{encoded}"}])["verify"]
            print(one_line_status("post-purge path verify", verify_resp))
            if verify_resp.get("status") != 404:
                raise RuntimeError("post-purge verification did not return 404")
        return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exc:
        print(f"error: {exc}", file=sys.stderr)
        raise SystemExit(1)
