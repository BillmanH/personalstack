# Connect to an Ubuntu NUC from Windows Using SSH

This guide explains how to enable SSH on an Ubuntu 24.04 NUC and connect to it from another Windows computer on the same network.

After password-based SSH is working, follow [Set Up SSH Key Authentication for the NUC](./ssh-key-authentication.md) to configure key-based access.

## Prerequisites

- The NUC is running Ubuntu 24.04 LTS.
- The NUC and Windows computer are connected to the same network.
- You know the username and password for the Ubuntu account.

## 1. Install the OpenSSH Server

On the Ubuntu NUC, run:

```bash
sudo apt update
sudo apt install -y openssh-server
```

## 2. Enable SSH at Startup

Enable the SSH socket and start it immediately:

```bash
sudo systemctl enable --now ssh.socket
```

Because the socket is enabled, SSH will become available automatically whenever the NUC restarts.

## 3. Verify That SSH Is Running

Run:

```bash
systemctl is-active ssh.socket
systemctl is-enabled ssh.socket
```

The expected results are:

```text
active
enabled
```

You can also view detailed status information:

```bash
systemctl status ssh.socket
```

Press `q` to exit the status screen.

## 4. Allow SSH Through the Ubuntu Firewall

Check whether the Ubuntu firewall is active:

```bash
sudo ufw status
```

If the firewall is active, allow SSH:

```bash
sudo ufw allow OpenSSH
```

Verify the rule:

```bash
sudo ufw status
```

If the firewall is inactive, no UFW rule is currently required.

## 5. Find the Ubuntu Username

Run:

```bash
whoami
```

Make a note of the returned username.

## 6. Find the NUC's IP Address

Run:

```bash
hostname -I
```

This may return one or more addresses, for example:

```text
192.168.1.123
```

For a connection from another computer on the same home network, use the private IPv4 address that normally begins with `192.168`, `10`, or `172.16` through `172.31`.

You can also display the address assigned specifically to the Wi-Fi interface:

```bash
ip -4 address show wlo1
```

Look for the address after `inet`.

If the NUC's IP address changes, you can also use the Xfinity app to find the address currently assigned to the NUC on your home network.

## 7. Connect from Windows

On the Windows computer, open PowerShell, Command Prompt, or Windows Terminal.

Run:

```powershell
ssh <ubuntu-username>@<nuc-ip-address>
```

Example:

```powershell
ssh william@192.168.1.123
```

Replace:

- `<ubuntu-username>` with the result from `whoami`.
- `<nuc-ip-address>` with the result from `hostname -I`.

## 8. Accept the Host Key

On the first connection, Windows may display a message asking whether you trust the host.

Type:

```text
yes
```

Press Enter, then enter the password for the Ubuntu account.

The password will not appear on the screen while you type. This is normal.

## 9. Exit the SSH Session

To close the remote session and return to the Windows prompt, run:

```bash
exit
```

## Reconnecting Later

As long as the NUC is powered on, connected to the network, and SSH is enabled, reconnect using:

```powershell
ssh <ubuntu-username>@<nuc-ip-address>
```

## Recommended: Keep the IP Address Consistent

The router may assign the NUC a different IP address after a restart. To avoid this, create a DHCP reservation for the NUC in the router's settings.

To find the Wi-Fi adapter's MAC address, run:

```bash
ip link show wlo1
```

Look for the value after `link/ether`.

Use that MAC address in the router's DHCP reservation configuration.

## Troubleshooting

### Test Whether the NUC Is Reachable

From Windows:

```powershell
ping <nuc-ip-address>
```

### Test Whether SSH Port 22 Is Reachable

From Windows PowerShell:

```powershell
Test-NetConnection <nuc-ip-address> -Port 22
```

Look for:

```text
TcpTestSucceeded : True
```

### Check SSH on the NUC

```bash
systemctl status ssh.socket
```

### Restart SSH Listening

```bash
sudo systemctl restart ssh.socket
```

### View Recent SSH Logs

```bash
sudo journalctl -u ssh.socket -u ssh --since "15 minutes ago"
```

### Confirm That Port 22 Is Listening

```bash
sudo ss -lntp | grep ':22'
```

## Security Note

This setup is intended for connecting over a trusted local network. Do not expose port 22 directly to the public internet through router port forwarding unless additional security controls are in place.
