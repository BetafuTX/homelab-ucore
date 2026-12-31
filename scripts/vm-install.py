"""Start a VM from the ISO and type the README's install steps on its console."""
import os
import pty
import re
import select
import sys
import time

INSTALL = ("sudo coreos-installer install /dev/vda "
           "--ignition-file /etc/homelab/homelab.ign && echo INSTALL''-DONE")

pid, fd = pty.fork()
if pid == 0:
    os.execvp(sys.argv[1], sys.argv[1:])

log = ""


def read(limit):
    """Read console output for up to limit seconds; False when the VM is gone."""
    global log
    if select.select([fd], [], [], limit)[0]:
        try:
            data = os.read(fd, 4096)
        except OSError:
            return False
        if not data:
            return False
        log += data.decode(errors="replace")
    return True


def wait(pattern, limit, start=0):
    end = time.time() + limit
    while time.time() < end:
        if re.search(pattern, log[start:]):
            return
        if not read(1):
            break
    os.kill(pid, 9)
    sys.exit(f"Never saw {pattern!r}. Console output:\n{log[-6000:]}")


def run(command, pattern, limit):
    start = len(log)
    os.write(fd, (command + "\r").encode())
    wait(pattern, limit, start)


wait(r"core@[\w-]+[^\n]*\$ ", 420)
print("PASS the live console signs in by itself")
time.sleep(3)
# The screen a person sees is tty1, so check that one as well.
run("ps -o user= -t tty1 | sort -u | tr '\\n' ' '; echo TTY''1-DONE", r"core [^\n]*TTY1-DONE", 60)
print("PASS the screen (tty1) signs in by itself")
run(INSTALL, r"INSTALL-DONE", 900)
print("PASS the documented install command")
os.write(fd, b"sudo poweroff\r")
end = time.time() + 180
while time.time() < end and read(1):
    pass
if os.waitpid(pid, os.WNOHANG)[0] == 0:
    time.sleep(3)
    if os.waitpid(pid, os.WNOHANG)[0] == 0:
        os.kill(pid, 9)
        sys.exit("The installer VM did not power off.")
