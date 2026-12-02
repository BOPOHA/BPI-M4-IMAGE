# Image configuration

`system-config/` contains default files at their installed paths.
`user-config/` contains personal overrides at the same paths.
The builder copies overrides after package installation and account creation.
Git ignores personal configuration.

## Default settings

| File under `system-config/etc/` | Setting |
| --- | --- |
| `hostname` | `bpi-m4`. |
| `NetworkManager/system-connections/wired.nmconnection` | DHCP Ethernet. |
| `sudoers.d/10-bpi-m4` | Passwordless sudo for wheel members. |
| `systemd/system-preset/00-bpi-m4.preset` | Enabled board services and disabled optional services. |
| `systemd/system/serial-getty@ttyS0.service.d/autologin.conf` | UART root autologin. |
| `systemd/system/default.target` | Console system target. |
| `systemd/system/fstrim.timer` | Timer masked. |
| `selinux/config` | SELinux disabled. |
| `yum.repos.d/bpi-m4.repo` | Board COPR repository with GPG checks. |
| `motd` | Board and SD expansion instructions. |

The local account is `fedora`. Root and user passwords are locked.
SSH uses public keys. New images generate new SSH host keys on first boot.

## Add an SSH public key

```sh
mkdir -p user-config/home/fedora/.ssh
cp "$HOME/.ssh/id_ed25519.pub" user-config/home/fedora/.ssh/authorized_keys
```

Do not copy a private key.
The builder assigns files under `/home/fedora` to the image account.
It sets SSH and NetworkManager file permissions after copying overrides.

## Disable UART autologin

Create this override before building:

```sh
mkdir -p user-config/etc/systemd/system/serial-getty@ttyS0.service.d
cat > user-config/etc/systemd/system/serial-getty@ttyS0.service.d/autologin.conf <<'EOF'
[Service]
ExecStart=
ExecStart=-/usr/sbin/agetty --noreset --noclear --keep-baud 115200 - ${TERM}
EOF
```

Use other native files in `user-config/etc/` to change hostname, services,
network settings, sudo policy, or SELinux settings.
The builder applies `systemctl --root=... preset-all` after both configuration trees.
Use a preset with a lower-numbered filename in `user-config/etc/systemd/system-preset/` to override
service enable or disable rules.

## Optional packages

Set `EXTRA_PACKAGES` to a space-separated list of RPM package names.
Use `bpi-m4-meta-xfce` for an Xfce Wayland desktop and Media boot.
The selected desktop RPM supplies the image setup helper and service preset.
No desktop packages are added to the default Server image.

```sh
make build IMAGE=out/desktop.img IMAGE_SIZE=8G EXTRA_PACKAGES=bpi-m4-meta-xfce
```

## Filesystem and rebuild

The builder creates an fstab entry with the new filesystem UUID.
An override at `user-config/etc/fstab` replaces that entry.
Check that the root UUID remains correct.

A nonempty image is reused. Configuration changes require a new image path
or removal of the generated image before rebuilding.
Run `make clean` only when generated images can be removed.
