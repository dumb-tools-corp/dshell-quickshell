#!/usr/bin/env python3
"""In-shell Arch/AUR/Flatpak upgrade runner with single-auth PTY sudo session.

Security properties:
- Reads the sudo password once from stdin (never passed via argv, env, or temp files).
- Forks a new session leader with an isolated PTY as its controlling terminal so
  `sudo -S -p '' -v` caches the credential for all subsequent `sudo` calls (including
  inside `yay`) without prompting a second time.
- Verifies cached sudo via `sudo -n -v` and immediately clears the password from memory.
- If the system's sudoers disables TTY credential caching (e.g. `timestamp_timeout=0`
  or `timestamp_type=ppid`), falls back to an in-memory `SO_PEERCRED`-restricted Unix
  socket for `SUDO_ASKPASS` (still never writing the password to disk).
- Explicitly revokes sudo credentials (`sudo -k`) and cleans up on exit.
"""

import argparse
import ctypes
import fcntl
import hmac
import os
import pty
import re
import secrets
import select
import shutil
import signal
import socket
import struct
import subprocess
import sys
import tempfile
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


def drain_pty(master_fd: int) -> None:
    while True:
        r, _, _ = select.select([master_fd], [], [], 0.02)
        if not r:
            break
        try:
            if not os.read(master_fd, 4096):
                break
        except OSError:
            break


def _is_descendant_pid(pid: int, ancestor_pid: int) -> bool:
    cur = pid
    for _ in range(32):
        if cur == ancestor_pid:
            return True
        if cur <= 1:
            return False
        try:
            with open(f"/proc/{cur}/stat", "r", encoding="utf-8", errors="ignore") as f:
                stat_txt = f.read()
            rparen = stat_txt.rfind(")")
            if rparen < 0:
                return False
            fields = stat_txt[rparen + 2 :].split()
            if len(fields) < 2:
                return False
            ppid = int(fields[1])
            if ppid == cur:
                return False
            cur = ppid
        except OSError:
            return False
    return False


def _parent_is_sudo(pid: int) -> bool:
    """Verify the direct parent of the askpass client is a root-owned sudo binary."""
    try:
        with open(f"/proc/{pid}/stat", "r", encoding="utf-8", errors="ignore") as f:
            stat_txt = f.read()
        rparen = stat_txt.rfind(")")
        if rparen < 0:
            return False
        fields = stat_txt[rparen + 2 :].split()
        if len(fields) < 2:
            return False
        ppid = int(fields[1])
        if ppid <= 1:
            return False
        with open(f"/proc/{ppid}/status", "r", encoding="utf-8", errors="ignore") as sf:
            euid = -1
            for line in sf:
                if line.startswith("Uid:"):
                    parts = line.split()
                    if len(parts) >= 3:
                        euid = int(parts[2])
                    break
        if euid != 0:
            return False
        with open(f"/proc/{ppid}/comm", "r", encoding="utf-8", errors="ignore") as cf:
            comm = cf.read().strip()
        return comm == "sudo"
    except OSError:
        return False


def start_askpass_server(pw_holder: list[str]) -> tuple[str, str, socket.socket, threading.Event]:
    """Start a PID-ancestry + nonce-authenticated Unix-socket SUDO_ASKPASS fallback."""
    runtime_base = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    if not os.path.isdir(runtime_base):
        runtime_base = "/tmp"
    tmp_dir = tempfile.mkdtemp(prefix="dshell-askpass-", dir=runtime_base)
    os.chmod(tmp_dir, 0o700)
    sock_path = os.path.join(tmp_dir, "sock")
    script_path = os.path.join(tmp_dir, "askpass.py")
    token = secrets.token_hex(16)

    srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    srv.bind(sock_path)
    os.chmod(sock_path, 0o600)
    srv.listen(4)
    srv.settimeout(0.25)

    my_uid = os.getuid()
    worker_pid = os.getpid()
    stop_ev = threading.Event()

    def serve() -> None:
        while not stop_ev.is_set():
            try:
                conn, _ = srv.accept()
            except socket.timeout:
                continue
            except OSError:
                break
            try:
                conn.settimeout(1.0)
                cred = conn.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, struct.calcsize("3i"))
                peer_pid, uid, _gid = struct.unpack("3i", cred)
                if uid == my_uid and _is_descendant_pid(peer_pid, worker_pid) and _parent_is_sudo(peer_pid) and pw_holder[0]:
                    presented = conn.recv(128).decode("utf-8", errors="ignore").strip()
                    if hmac.compare_digest(presented, token):
                        conn.sendall((pw_holder[0] + "\n").encode("utf-8"))
            except OSError:
                pass
            finally:
                try:
                    conn.close()
                except OSError:
                    pass

    t = threading.Thread(target=serve, daemon=True)
    t.start()

    with open(script_path, "w", encoding="utf-8") as f:
        f.write(
            "#!/usr/bin/env python3\n"
            "import socket, sys\n"
            f"s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)\n"
            f"s.connect({sock_path!r})\n"
            f"s.sendall({(token + '\\n').encode('utf-8')!r})\n"
            "data = b''\n"
            "while True:\n"
            "    c = s.recv(4096)\n"
            "    if not c: break\n"
            "    data += c\n"
            "sys.stdout.buffer.write(data)\n"
        )
    os.chmod(script_path, 0o700)
    return tmp_dir, script_path, srv, stop_ev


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
    term_sent_at = 0.0
    kill_sent = False

    while True:
        if stop_flag[0]:
            now = time.monotonic()
            if term_sent_at == 0.0:
                term_sent_at = now
                try:
                    # Send Ctrl-C over the controlling PTY so setuid sudo receives SIGINT.
                    os.write(master_fd, b"\x03")
                except OSError:
                    pass
                try:
                    proc.terminate()
                except OSError:
                    pass
            elif not kill_sent and (now - term_sent_at) >= 15.0:
                kill_sent = True
                try:
                    proc.kill()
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
                if len(buf) > 65536 and "\n" not in buf and "\r" not in buf:
                    buf = buf[-16384:]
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


def run_session_worker(args: argparse.Namespace, need_sudo: bool, pw_r: int, master_fd: int, slave_fd: int, orig_ppid: int) -> int:
    signal.signal(signal.SIGHUP, signal.SIG_IGN)
    try:
        ctypes.CDLL("libc.so.6").prctl(1, signal.SIGTERM, 0, 0, 0)
    except Exception:
        pass
    if os.getppid() != orig_ppid:
        os.close(pw_r)
        return 130
    os.setsid()
    fcntl.ioctl(slave_fd, termios.TIOCSCTTY, 0)

    pw_holder = [""]
    if need_sudo:
        with os.fdopen(pw_r, "r", encoding="utf-8", errors="replace") as f:
            pw_holder[0] = f.readline().rstrip("\r\n")
        if not pw_holder[0]:
            emit("AUTH_FAIL")
            return 2
    else:
        os.close(pw_r)

    env = os.environ.copy()
    env["TERM"] = "dumb"
    env["LC_ALL"] = "C.UTF-8"

    stop_flag = [False]
    keepalive_stop = threading.Event()
    keepalive_thread = None
    askpass_dir = ""
    askpass_sock = None
    askpass_stop = None
    use_askpass = False

    def handle_sigterm(_signum, _frame):
        stop_flag[0] = True
        keepalive_stop.set()

    signal.signal(signal.SIGTERM, handle_sigterm)
    signal.signal(signal.SIGINT, handle_sigterm)

    try:
        if need_sudo:
            # 1. Clear any stale timestamp on this PTY separately (never combine -k with -v,
            #    because `sudo -k -v` refuses to write a cached timestamp!).
            try:
                subprocess.run(
                    ["sudo", "-k"],
                    stdin=slave_fd,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    env=env,
                    timeout=5,
                )
            except Exception:
                pass

            # 2. Validate password and record TTY credential on our isolated PTY.
            auth_proc = subprocess.Popen(
                ["sudo", "-S", "-p", "", "-v"],
                stdin=subprocess.PIPE,
                stdout=slave_fd,
                stderr=slave_fd,
                env=env,
            )
            try:
                auth_proc.communicate((pw_holder[0] + "\n").encode("utf-8"), timeout=15)
            except subprocess.TimeoutExpired:
                auth_proc.kill()
                auth_proc.wait()
                pw_holder[0] = ""
                emit("AUTH_FAIL")
                return 2

            drain_pty(master_fd)

            if auth_proc.returncode != 0:
                pw_holder[0] = ""
                emit("AUTH_FAIL")
                return 2

            # 3. Verify whether `sudo -n -v` sees the cached TTY timestamp.
            try:
                check_rc = subprocess.run(
                    ["sudo", "-n", "-v"],
                    stdin=slave_fd,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    env=env,
                    timeout=5,
                ).returncode
            except (subprocess.TimeoutExpired, OSError):
                check_rc = 1

            if check_rc == 0:
                # Standard path: TTY credential cached; wipe password from RAM right away.
                pw_holder[0] = ""
                emit("AUTH_OK")

                def keepalive_loop():
                    while not keepalive_stop.wait(45.0):
                        try:
                            subprocess.run(
                                ["sudo", "-n", "-v"],
                                stdin=slave_fd,
                                stdout=subprocess.DEVNULL,
                                stderr=subprocess.DEVNULL,
                                env=env,
                                timeout=10,
                            )
                        except Exception:
                            pass

                keepalive_thread = threading.Thread(target=keepalive_loop, daemon=True)
                keepalive_thread.start()
            else:
                # Fallback for sudoers with `timestamp_timeout=0` or `timestamp_type=ppid`:
                # serve password strictly over an in-memory UID-checked Unix socket.
                use_askpass = True
                askpass_dir, askpass_script, askpass_sock, askpass_stop = start_askpass_server(pw_holder)
                env["SUDO_ASKPASS"] = askpass_script
                emit("AUTH_OK")
        else:
            emit("AUTH_OK")

        if args.pacman and not stop_flag[0]:
            emit("STAGE|Updating Pacman packages…")
            pac_cmd = (
                ["sudo", "-A", "pacman", "-Syu", "--noconfirm"]
                if use_askpass
                else ["sudo", "-n", "pacman", "-Syu", "--noconfirm"]
            )
            rc, last = run_in_pty(pac_cmd, slave_fd, master_fd, env, stop_flag)
            if rc != 0:
                emit(f"DONE|{rc}|Pacman failed: {last or f'exit {rc}'}")
                return rc

        if args.yay and not stop_flag[0]:
            emit("STAGE|Updating AUR packages…")
            yay_cmd = [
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
            ]
            if use_askpass:
                yay_cmd.extend(["--sudoflags", "-A"])
            rc, last = run_in_pty(yay_cmd, slave_fd, master_fd, env, stop_flag)
            if rc != 0:
                emit(f"DONE|{rc}|AUR update failed: {last or f'exit {rc}'}")
                return rc

        # Revoke sudo credentials and tear down askpass before running unprivileged flatpak.
        def revoke_sudo_resources() -> None:
            nonlocal keepalive_thread, askpass_dir, askpass_sock, askpass_stop, use_askpass
            pw_holder[0] = ""
            keepalive_stop.set()
            if keepalive_thread is not None:
                keepalive_thread.join(timeout=1.5)
                keepalive_thread = None
            if askpass_stop is not None:
                askpass_stop.set()
                askpass_stop = None
            if askpass_sock is not None:
                try:
                    askpass_sock.close()
                except OSError:
                    pass
                askpass_sock = None
            if askpass_dir:
                shutil.rmtree(askpass_dir, ignore_errors=True)
                askpass_dir = ""
            env.pop("SUDO_ASKPASS", None)
            use_askpass = False
            if need_sudo:
                try:
                    subprocess.run(
                        ["sudo", "-k"],
                        stdin=slave_fd,
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL,
                        env=env,
                        timeout=5,
                    )
                except Exception:
                    pass

        if args.flatpak and not stop_flag[0]:
            revoke_sudo_resources()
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
        pw_holder[0] = ""
        keepalive_stop.set()
        if keepalive_thread is not None:
            keepalive_thread.join(timeout=1.5)
        if askpass_stop is not None:
            askpass_stop.set()
        if askpass_sock is not None:
            try:
                askpass_sock.close()
            except OSError:
                pass
        if askpass_dir:
            shutil.rmtree(askpass_dir, ignore_errors=True)
        if need_sudo:
            try:
                subprocess.run(
                    ["sudo", "-k"],
                    stdin=slave_fd,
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
        del raw_pw
        if not pw:
            emit("AUTH_FAIL")
            return 2

    master_fd, slave_fd = pty.openpty()
    pw_r, pw_w = os.pipe()

    orig_ppid = os.getpid()
    pid = os.fork()
    if pid == 0:
        os.close(pw_w)
        try:
            rc = run_session_worker(args, need_sudo, pw_r, master_fd, slave_fd, orig_ppid)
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
