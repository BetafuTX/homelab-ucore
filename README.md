# Homelab ucore image

A custom server image built on `ghcr.io/ublue-os/ucore-hci:stable`, plus an installer ISO made from it.

## What is in it

| Piece | How it is set up |
|---|---|
| Docker, Compose, Buildx | From ucore. `docker.service` starts at boot. |
| [Arcane](https://github.com/getarcaneapp/arcane) | Starts as a container at first boot on port 3552. Compose projects live in `/srv/docker`. |
| Cockpit | On, port 9090. Files, machines, networking, Podman, SELinux, storage and ZFS apps come from ucore; OSTree updates and diagnostic reports are added here. |
| NetBird client | Service on. Joins at first boot if you supply a setup key. |
| Homebrew | Set up at first boot, updated daily, owned by `admin`. |
| Bold Brew (`bbrew`) and Fresh (`fresh`) | Installed by Homebrew at first boot, so they need internet that first time. |
| SSH server | On, with password sign-in for `admin` and none for root. |
| Tailscale | Comes with ucore, left off because it uses the same address range as NetBird. |

Change Fedora packages in `build_files/packages.txt` and Homebrew ones in `system_files/usr/share/homelab/Brewfile` (the Brewfile is applied at first boot only).

## Build it

1. Push this repository to GitHub. **Build image** runs on each push and daily, and publishes `ghcr.io/OWNER/REPO:stable`.
2. Make the package public (GitHub profile > Packages > the package > Package settings). The server pulls updates without signing in. Nothing secret goes into the image.
3. Run **Build ISO** from the Actions tab and download `installer-iso`. The ISO is several GB, more than a private repository's free artifact storage, so a public repository is simpler. On your own Linux machine, run `scripts/build-iso.sh ghcr.io/OWNER/REPO:stable`, then `scripts/personalize-iso.sh` on the result.

To try an ISO in a throwaway VM on GitHub first, run **Test ISO** with the number from the Build ISO run's address.

## Install it

1. Write the downloaded `ready-...iso` to a USB stick.
2. Turn Secure Boot off in the firmware settings and boot the stick. It opens a command line and shows these steps.
3. Find the disk with `lsblk`, then install. **This erases that disk.**

   ```
   sudo coreos-installer install /dev/YOUR_DISK --ignition-file /etc/homelab/homelab.ign
   sudo reboot
   ```

4. Optional: to turn Secure Boot back on, first run `sudo mokutil --import /etc/pki/akmods/certs/akmods-ublue.der`, reboot and enroll the key. See the [ucore guide](https://projectucore.org/docs/secure-boot/).

To use your own password, an SSH key or a NetBird setup key from the start, copy `config/homelab.bu` to `config/homelab.local.bu`, edit it, and run `scripts/personalize-iso.sh path/to/ready-...iso` (needs Docker or Podman). That ISO then holds your secrets, so keep it private.

## First sign-in

The user is `admin` with password `admin`. The first sign-in, by SSH, Cockpit or at the console, makes you choose a new one. Do it right after installing: until then anyone on your network can sign in. Root has no password and cannot sign in.

- SSH: `ssh admin@SERVER`. Passwords and keys both work.
- Cockpit: `https://SERVER:9090`.
- Arcane: `http://SERVER:3552`, user `arcane`. It makes its own first password: `sudo cat /var/lib/docker/volumes/arcane_arcane-data/_data/initial-admin-password`.
- NetBird: `sudo netbird up`, unless you supplied a setup key.

## Good to know

- `admin` can run Docker without `sudo`, which amounts to root access.
- SELinux is on. Bind mounts in Compose files usually need `:z` (shared) or `:Z` (one container only), for example `./data:/data:z`.
- Docker's published ports are reachable from the LAN whatever firewalld says. Use `127.0.0.1:8080:80` for ones that should not be.
- Edit system files with `sudoedit FILE`; it opens Fresh.
- Updates download in the background and apply at the next reboot. The server restarts itself on Sundays at 5 AM US Central, only if an update is waiting. `sudo rpm-ostree rollback` and a reboot return to the previous version.
- To change the time, run `sudo systemctl edit homelab-update-reboot.timer` and add `[Timer]`, an empty `OnCalendar=` and then your own, such as `OnCalendar=Sat 03:00 America/Chicago`. To stop it, run `sudo systemctl disable --now homelab-update-reboot.timer`.
- After any restart, containers come back only if they have a restart policy such as `restart: unless-stopped`, and virtual machines only if autostart is on.
- **Keep daily builds on** makes a small commit when the repository has been quiet for 25 days, because GitHub stops scheduled builds after 60.
- Updates are not signature-checked; the server trusts what your GHCR package serves over HTTPS.
