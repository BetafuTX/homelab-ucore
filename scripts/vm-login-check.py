"""Sign in to the test VM with the default password, change it, run checks."""
import os
import pty
import re
import select
import sys
import time

NEW = "Correct-Horse-91x"
SSH = ["ssh", "-p", "2222", "-o", "StrictHostKeyChecking=no",
       "-o", "UserKnownHostsFile=/dev/null", "-o", "LogLevel=ERROR",
       "-o", "ConnectTimeout=10", "-o", "PubkeyAuthentication=no"]

CHECKS = r"""
fail=0
check() { if "$@" >/dev/null 2>&1; then echo "PASS $*"; else echo "FAIL $*"; fail=1; fi; }
for i in $(seq 40); do
  [ -x /home/linuxbrew/.linuxbrew/bin/fresh ] && [ -x /home/linuxbrew/.linuxbrew/bin/bbrew ] &&
  curl -fs -o /dev/null http://127.0.0.1:3552 && curl -fks -o /dev/null https://127.0.0.1:9090 && break
  sleep 10
done
for u in docker netbird arcane cockpit-ws sshd firewalld; do check systemctl is-active $u.service; done
check docker ps
check docker compose version
check curl -fs http://127.0.0.1:3552
check curl -fks https://127.0.0.1:9090
check /home/linuxbrew/.linuxbrew/bin/bbrew --version
check /home/linuxbrew/.linuxbrew/bin/fresh --version
check sudo -n test -s /var/lib/docker/volumes/arcane_arcane-data/_data/initial-admin-password
check netbird status
check sh -c '! getent passwd core'
check sh -c 'sudo -n getent shadow root | grep -q "^root:[!*]"'
check sh -c 'getenforce | grep -q Enforcing'
check sh -c 'rpm-ostree status | grep -q homelab-ucore'
rpm-ostree status
systemctl --failed --no-pager
if [ $fail != 0 ]; then
  sudo -n journalctl -b --no-pager -n 25 -u homelab-brew.service -u brew-setup.service
  sudo -n journalctl -b --no-pager -g 'avc:.*denied' | tail -n 15
fi
[ $fail = 0 ] && echo ALL-CHECKS-PASSED
""".strip()


def ssh(user, command, answers, limit):
    pid, fd = pty.fork()
    if pid == 0:
        os.execvp("ssh", [*SSH, f"{user}@127.0.0.1", command])
    out, tail, answers = "", "", list(answers)
    end = time.time() + limit
    while time.time() < end:
        if not select.select([fd], [], [], 1)[0]:
            continue
        try:
            data = os.read(fd, 4096).decode(errors="replace")
        except OSError:
            break
        if not data:
            break
        out += data
        tail += data
        if re.search(r"password: ?$", tail.lower()):
            if not answers:
                break
            os.write(fd, (answers.pop(0) + "\n").encode())
            tail = ""
    os.close(fd)
    return out


deadline = time.time() + 600
while True:
    out = ssh("admin", "echo SIGNED-IN", ["admin", "admin", NEW, NEW], 60)
    if "SIGNED-IN" in out:
        break
    if time.time() > deadline:
        sys.exit("Could not sign in:\n" + out)
    time.sleep(10)
print(out)
if "required to change your password" not in out:
    sys.exit("The default password was accepted without a forced change.")
if "SIGNED-IN" in ssh("admin", "echo SIGNED-IN", ["admin"], 30):
    sys.exit("The default password still works.")
if "SIGNED-IN" in ssh("root", "echo SIGNED-IN", ["admin"], 30):
    sys.exit("Root could sign in.")
out = ssh("admin", CHECKS, [NEW], 560)
print(out)
if "ALL-CHECKS-PASSED" not in out.splitlines():
    sys.exit("Some checks failed.")


def boot_id():
    found = re.search(r"boot=([0-9a-f-]{36})",
                      ssh("admin", "echo boot=$(cat /proc/sys/kernel/random/boot_id)", [NEW], 30))
    return found and found.group(1)


def restart(command, what):
    before = boot_id()
    print(ssh("admin", command, [NEW], 420))
    end = time.time() + 300
    while time.time() < end:
        now = boot_id()
        if now and now != before:
            print("PASS", what)
            return
        time.sleep(5)
    sys.exit(f"The server did not restart: {what}")


# Update the server the way an installed one gets it, then try the weekly restart.
restart("sudo rpm-ostree upgrade && sudo systemctl reboot", "update to the published image")
before = boot_id()
out = ssh("admin", "systemctl is-active homelab-update-reboot.timer; "
          "systemctl list-timers --no-pager homelab-update-reboot.timer; "
          "sudo systemctl start homelab-update-reboot.service; "
          "sudo journalctl -b --no-pager -u homelab-update-reboot.service", [NEW], 60)
print(out)
time.sleep(20)
if "active" not in out.split() or "Not restarting" not in out or boot_id() != before:
    sys.exit("The weekly restart is off, or restarted with no update waiting.")
print("PASS no restart when no update is waiting")
restart("sudo rpm-ostree kargs --append=homelab.test=1 && "
        "sudo systemctl start homelab-update-reboot.service", "restart when an update is waiting")
if "homelab.test=1" not in ssh("admin", "cat /proc/cmdline", [NEW], 30):
    sys.exit("The waiting update was not applied.")
print("PASS the waiting update was applied")
