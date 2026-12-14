#!/usr/bin/env python3
"""hey 기록기: 셸을 새 pty 안에서 띄우고, 화면에 나가는 출력을 로그 파일에도 쓴다.

- zshrc 가 터미널을 열 때 `HEY_REC_FILE=<로그> python3 -I rec.py zsh` 로 부른다.
- 창 크기 변경(SIGWINCH)을 안쪽 셸로 전달한다. macOS script(1) 는 전달하지 않아서 직접 만들었다.
- 안쪽 셸에 HEY_REC_PID(이 프로세스 pid)를 넘긴다. hey.zsh 는 $PPID 가 이 값일 때만 기록을 쓴다.
- 시작에 실패하면 97 로 끝난다. zshrc 는 이때 기록 없이 셸을 그대로 띄운다.
- 안쪽 셸이 스스로 끝났을 때만 그 종료 코드를 HEY_REC_STATUS 파일에 쓴다. 파일이 없으면
  (기록기가 예외나 kill 로 멈춤) zshrc 는 창을 닫지 않고 기록 없이 셸을 다시 띄운다.
- 로그 파일에 쓰다가 실패하면 기록만 멈추고 화면 중계는 계속한다.
- 끝날 때 로그를 지운다. 로그가 HEY_REC_MAX 바이트(기본 50MB)를 넘으면 비우고 다시 쓴다.
"""
import fcntl
import os
import select
import signal
import sys
import termios
import time
import tty

SETUP_FAILED = 97
CRASHED = 98
MAX_BYTES = int(os.environ.get("HEY_REC_MAX", 50 * 1024 * 1024))


def write_all(fd, data):
    while data:
        n = os.write(fd, data)
        data = data[n:]


def winsize(fd):
    return fcntl.ioctl(fd, termios.TIOCGWINSZ, b"\0" * 8)


def main():
    path = os.environ.get("HEY_REC_FILE")
    status_path = os.environ.get("HEY_REC_STATUS")
    cmd = sys.argv[1:]
    if not path or not cmd:
        return SETUP_FAILED
    try:
        log = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_APPEND | os.O_TRUNC, 0o600)
        attrs = termios.tcgetattr(0)
        size = winsize(0)
        master, slave = os.openpty()
        termios.tcsetattr(slave, termios.TCSANOW, attrs)
        fcntl.ioctl(slave, termios.TIOCSWINSZ, size)
    except OSError as e:
        sys.stderr.write(f"hey 기록기: 시작 실패 ({e}). 기록 없이 계속합니다.\n")
        return SETUP_FAILED

    started = time.monotonic()
    pid = os.fork()
    if pid == 0:
        try:
            os.close(master)
            os.close(log)
            os.setsid()
            fcntl.ioctl(slave, termios.TIOCSCTTY, 0)
            for fd in (0, 1, 2):
                os.dup2(slave, fd)
            if slave > 2:
                os.close(slave)
            os.environ["HEY_REC_PID"] = str(os.getppid())
            os.execvp(cmd[0], cmd)
        finally:
            os._exit(127)

    os.close(slave)

    def on_winch(*_):
        try:
            fcntl.ioctl(master, termios.TIOCSWINSZ, winsize(0))
        except OSError:
            pass

    def on_hangup(*_):
        try:
            os.kill(pid, signal.SIGHUP)
        except OSError:
            pass

    signal.signal(signal.SIGWINCH, on_winch)
    signal.signal(signal.SIGHUP, on_hangup)
    signal.signal(signal.SIGTERM, on_hangup)

    written = 0
    logging = True
    clean = False  # 안쪽 셸이나 터미널 쪽이 끝나서 멈췄는가 (기록기 문제가 아니라)
    tty.setraw(0)
    try:
        while True:
            r, _, _ = select.select([0, master], [], [])
            if master in r:
                try:
                    data = os.read(master, 65536)
                except OSError:
                    data = b""
                if not data:
                    clean = True
                    break
                try:
                    write_all(1, data)
                except OSError:
                    on_hangup()
                    clean = True
                    break
                if logging:
                    try:
                        if written > MAX_BYTES:
                            os.ftruncate(log, 0)
                            written = 0
                        write_all(log, data)
                        written += len(data)
                    except Exception:
                        logging = False
            if 0 in r:
                data = os.read(0, 65536)
                if not data:
                    on_hangup()
                    clean = True
                    break
                write_all(master, data)
    except Exception:
        clean = False
    finally:
        try:
            termios.tcsetattr(0, termios.TCSAFLUSH, attrs)
        except Exception:
            pass
        try:
            os.unlink(path)
        except OSError:
            pass

    if not clean:
        on_hangup()
        try:
            os.waitpid(pid, 0)
        except OSError:
            pass
        return CRASHED

    _, status = os.waitpid(pid, 0)
    if os.WIFEXITED(status):
        code = os.WEXITSTATUS(status)
        # 셸 실행 자체가 실패했으면 기록 없이 띄우도록 알린다.
        if code == 127 and time.monotonic() - started < 2:
            return SETUP_FAILED
    else:
        code = 128 + os.WTERMSIG(status)
    if status_path:
        try:
            with open(status_path, "w") as f:
                f.write(str(code))
        except OSError:
            pass
    return code


if __name__ == "__main__":
    sys.exit(main())
