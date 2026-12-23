#!/usr/bin/env python3
"""Zero-dependency dynamic autotiling daemon for i3 using raw i3 IPC."""
import json
import os
import socket
import struct
import subprocess

MAGIC = b"i3-ipc"
HDR_FMT = "<6sII"
HDR_SIZE = struct.calcsize(HDR_FMT)

RUN_COMMAND = 0
SUBSCRIBE = 2
GET_TREE = 4


def get_socket_path() -> str:
    sock = os.environ.get("I3SOCK")
    if sock and os.path.exists(sock):
        return sock
    return subprocess.check_output(["i3", "--get-socketpath"], text=True).strip()


def send_msg(conn: socket.socket, msg_type: int, payload: bytes = b"") -> None:
    conn.sendall(struct.pack(HDR_FMT, MAGIC, len(payload), msg_type) + payload)


def recv_msg(conn: socket.socket) -> tuple[int, bytes]:
    hdr = b""
    while len(hdr) < HDR_SIZE:
        chunk = conn.recv(HDR_SIZE - len(hdr))
        if not chunk:
            raise EOFError("i3 IPC socket closed")
        hdr += chunk
    magic, length, msg_type = struct.unpack(HDR_FMT, hdr)
    if magic != MAGIC:
        raise ValueError("Invalid i3 IPC magic")
    body = b""
    while len(body) < length:
        chunk = conn.recv(length - len(body))
        if not chunk:
            raise EOFError("i3 IPC socket closed")
        body += chunk
    return msg_type, body


def connect(sock_path: str) -> socket.socket:
    c = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    c.connect(sock_path)
    return c


def rpc(conn: socket.socket, msg_type: int, payload: bytes = b"") -> object:
    send_msg(conn, msg_type, payload)
    _, body = recv_msg(conn)
    return json.loads(body.decode("utf-8"))


def find_focused(node: dict, parent: dict | None = None) -> tuple[dict | None, dict | None]:
    if node.get("focused"):
        return node, parent
    for key in ("nodes", "floating_nodes"):
        for child in node.get(key) or ():
            res = find_focused(child, node)
            if res[0] is not None:
                return res
    return None, None


def main() -> int:
    try:
        sock_path = get_socket_path()
    except Exception:
        return 1

    with connect(sock_path) as sub, connect(sock_path) as cmd_conn:
        send_msg(sub, SUBSCRIBE, b'["window"]')
        _, ack = recv_msg(sub)
        if not json.loads(ack).get("success"):
            return 1

        while True:
            try:
                _, body = recv_msg(sub)
            except (EOFError, OSError):
                break
            ev = json.loads(body.decode("utf-8"))
            if ev.get("change") not in ("focus", "new"):
                continue
            try:
                tree = rpc(cmd_conn, GET_TREE)
            except (EOFError, OSError):
                break
            focused, parent = find_focused(tree)
            if not focused or not parent:
                continue
            if focused.get("floating") in ("user_on", "auto_on") or focused.get("fullscreen_mode", 0) != 0:
                continue
            if parent.get("layout") in ("tabbed", "stacked"):
                continue
            rect = focused.get("rect", {})
            w, h = rect.get("width", 0), rect.get("height", 0)
            if w <= 0 or h <= 0:
                continue
            desired = "vertical" if h > w else "horizontal"
            if parent.get("orientation") == desired:
                continue
            cmd = f"split {desired}".encode("ascii")
            try:
                rpc(cmd_conn, RUN_COMMAND, cmd)
            except (EOFError, OSError):
                break
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
