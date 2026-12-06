#!/usr/bin/env python3
"""In-shell Arch/AUR/Flatpak upgrade runner with single-auth PTY sudo session.

Security properties:
- Reads the sudo password once from stdin (never passed via argv, env, or temp files).
- Forks a new session leader with an isolated PTY as its controlling terminal so
  `sudo -k -S -p '' -v` and all subsequent `sudo` calls (including inside `yay`) share
  one TTY credential without prompting a second time.
- Clears the password from memory immediately after `sudo -v` completes and revokes the
  sudo timestamp (`sudo -k`) on exit.
"""

import argparse
import fcntl
import os
import pty
import re
import select
import signal
import subprocess
import sys
import termios
import threading
import time

ANSI_RE = re.compile(r"\x1b\[[0-9;?]*[ -/]*[@-~]|\x1b\][^\x07]*\x07|\r")


def emit(line: str) -> None:
    try:
        sys.stdout.write(line + "\n")
        sys.stdout.flush()
    except BrokenPipeError:
        pass


def clean_line(raw: str) -> str:
    text = ANSI_RE.sub("", raw).strip()
    return " ".join(text.split())


def run_in_pty(cmd: list[str], slave_fd: int, master_fd: int, env: dict, stop_flag: list[bool]) -> tuple[int, str]:
    """Run a command attached to the shared PTY, streaming cleaned status lines."""
    proc = subprocess.Popen(
        cmd,
        stdin=slave_fd,
        stdout=slave_fd,
        stderr=slave_fd,
        env=env,
        close_fds=True,
    )
    last_meaningful = ""
    last_emit = 0.0
    buf = ""

    while True:
        if stop_flag[0]:
            try:
                proc.terminate()
            except OSError:
                pass
        r, _, _ = select.select([master_fd], [], [], 0.15)
        if r:
            try:
                chunk = os.read(master_fd, 4096)
            except OSError:
                chunk = b""
            if chunk:
                buf += chunk.decode("utf-8", errors="replace")
                while "\n" in buf or "\r" in buf:
                    idx_n = buf.find("\n")
                    idx_r = buf.find("\r")
                    if idx_n == -1:
                        cut = idx_r
                    elif idx_r == -1:
                        cut = idx_n
                    else:
                        cut = min(idx_n, idx_r)
                    part = buf[:cut]
                    buf = buf[cut + 1 :]
                    cleaned = clean_line(part)
                    if cleaned:
                        last_meaningful = cleaned
                        now = time.monotonic()
                        if now - last_emit >= 0.12:
                            emit("LOG|" + cleaned[:140])
                            last_emit = now
        if proc.poll() is not None:
            while True:
                r2, _, _ = select.select([master_fd], [], [], 0.05)
                if not r2:
                    break
                try:
                    chunk = os.read(master_fd, 4096)
                except OSError:
                    break
                if not chunk:
                    break
                buf += chunk.decode("utf-8", errors="replace")
            for part in re.split(r"[\r\n]+", buf):
                cleaned = clean_line(part)
                if cleaned:
                    last_meaningful = cleaned
            if last_meaningful:
                emit("LOG|" + last_meaningful[:140])
            break

    return proc.returncode or 0, last_meaningful


def run_session_worker(args: argparse.Namespace, need_sudo: bool, pw_r: int, master_fd: int, slave_fd: int) -> int:
    os.setsid()
    fcntl.ioctl(slave_fd, termios.TIOCSCTTY, 0)

    pw = ""
    if need_sudo:
        with os.fdopen(pw_r, "r", encoding="utf-8", errors="replace") as f:
            pw = f.readline().rstrip("\r\n")
        if not pw:
            emit("AUTH_FAIL")
            return 2
    else:
        os.close(pw_r)

    env = os.environ.copy()
    env["TERM"] = "dumb"
    env["LC_ALL"] = "C.UTF-8"

    stop_flag = [False]
    keepalive_stop = threading.Event()

    def handle_sigterm(_signum, _frame):
        stop_flag[0] = True
        keepalive_stop.set()

    signal.signal(signal.SIGTERM, handle_sigterm)
    signal.signal(signal.SIGINT, handle_sigterm)

    try:
        if need_sudo:
            auth_proc = subprocess.Popen(
                ["sudo", "-k", "-S", "-p", "", "-v"],
                stdin=subprocess.PIPE,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                env=env,
            )
            try:
                auth_proc.communicate((pw + "\n").encode("utf-8"), timeout=15)
            except subprocess.TimeoutExpired:
                auth_proc.kill()
                auth_proc.wait()
                pw = ""
                emit("AUTH_FAIL")
                return 2
            finally:
                pw = ""

            if auth_proc.returncode != 0:
                emit("AUTH_FAIL")
                return 2

            emit("AUTH_OK")

            def keepalive_loop():
                while not keepalive_stop.wait(45.0):
                    try:
                        subprocess.run(
                            ["sudo", "-n", "-v"],
                            stdin=subprocess.DEVNULL,
                            stdout=subprocess.DEVNULL,
                            stderr=subprocess.DEVNULL,
                            env=env,
                            timeout=10,
                        )
                    except Exception:
                        pass

            ka_thread = threading.Thread(target=keepalive_loop, daemon=True)
            ka_thread.start()
        else:
            emit("AUTH_OK")

        if args.pacman and not stop_flag[0]:
            emit("STAGE|Updating Pacman packages…")
            rc, last = run_in_pty(
                ["sudo", "-n", "pacman", "-Syu", "--noconfirm"],
                slave_fd,
                master_fd,
                env,
                stop_flag,
            )
            if rc != 0:
                emit(f"DONE|{rc}|Pacman failed: {last or f'exit {rc}'}")
                return rc

        if args.yay and not stop_flag[0]:
            emit("STAGE|Updating AUR packages…")
            rc, last = run_in_pty(
                [
                    "yay",
                    "-Sua",
                    "--noconfirm",
                    "--answerdiff",
                    "None",
                    "--answerclean",
                    "None",
                    "--answeredit",
                    "None",
                    "--answerupgrade",
                    "None",
                ],
                slave_fd,
                master_fd,
                env,
                stop_flag,
            )
            if rc != 0:
                emit(f"DONE|{rc}|AUR update failed: {last or f'exit {rc}'}")
                return rc

        if args.flatpak and not stop_flag[0]:
            emit("STAGE|Updating Flatpak apps…")
            rc, last = run_in_pty(
                ["flatpak", "update", "-y", "--noninteractive"],
                slave_fd,
                master_fd,
                env,
                stop_flag,
            )
            if rc != 0:
                emit(f"DONE|{rc}|Flatpak update failed: {last or f'exit {rc}'}")
                return rc

        if stop_flag[0]:
            emit("DONE|130|Upgrade cancelled")
            return 130

        emit("DONE|0|All updates installed successfully")
        return 0
    finally:
        keepalive_stop.set()
        if need_sudo:
            try:
                subprocess.run(
                    ["sudo", "-k"],
                    stdin=subprocess.DEVNULL,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    env=env,
                    timeout=5,
                )
            except Exception:
                pass
        try:
            os.close(slave_fd)
        except OSError:
            pass
        try:
            os.close(master_fd)
        except OSError:
            pass


def main() -> int:
    parser = argparse.ArgumentParser(description="Quickshell system upgrade runner")
    parser.add_argument("--pacman", action="store_true", help="Upgrade official repos via pacman")
    parser.add_argument("--yay", action="store_true", help="Upgrade AUR packages via yay")
    parser.add_argument("--flatpak", action="store_true", help="Upgrade Flatpak applications")
    parser.add_argument("--no-sudo", action="store_true", help="Skip sudo authentication (flatpak-only)")
    args = parser.parse_args()

    need_sudo = (args.pacman or args.yay) and not args.no_sudo

    pw = ""
    if need_sudo:
        raw_pw = sys.stdin.readline()
        pw = raw_pw.rstrip("\r\n")
        if not pw:
            emit("AUTH_FAIL")
            return 2

    master_fd, slave_fd = pty.openpty()
    pw_r, pw_w = os.pipe()

    pid = os.fork()
    if pid == 0:
        os.close(pw_w)
        try:
            rc = run_session_worker(args, need_sudo, pw_r, master_fd, slave_fd)
        except Exception as exc:
            emit(f"DONE|1|{exc}")
            rc = 1
        os._exit(rc)

    os.close(pw_r)
    os.close(slave_fd)
    os.close(master_fd)

    if need_sudo:
        try:
            with os.fdopen(pw_w, "w", encoding="utf-8") as f:
                f.write(pw + "\n")
        except OSError:
            pass
        pw = ""
    else:
        os.close(pw_w)

    def forward_signal(signum, _frame):
        try:
            os.killpg(pid, signum)
        except OSError:
            try:
                os.kill(pid, signum)
            except OSError:
                pass

    signal.signal(signal.SIGTERM, forward_signal)
    signal.signal(signal.SIGINT, forward_signal)

    _, status = os.waitpid(pid, 0)
    if os.WIFEXITED(status):
        return os.WEXITSTATUS(status)
    return 1


if __name__ == "__main__":
    sys.exit(main())
