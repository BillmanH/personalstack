# Set Up SSH Key Authentication for the NUC

This guide configures key-based SSH access from Windows to the Ubuntu NUC. It uses these defaults:

- NUC address: `10.0.0.110`
- Ubuntu user: `billmanh`
- Windows private key: `$HOME\.ssh\personalstack-nuc`
- Windows public key: `$HOME\.ssh\personalstack-nuc.pub`

Keep password authentication enabled until key-based authentication has been tested successfully.

## Option 1: Use the Setup Script

From PowerShell in the repository root, run:

```powershell
PowerShell -ExecutionPolicy Bypass -File .\scripts\Enable-NucSshAccess.ps1
```

The script:

1. Creates a dedicated Ed25519 key if one does not already exist.
2. Prompts for the NUC password while installing the public key.
3. Repairs Windows line endings in `authorized_keys`.
4. Sets the required remote permissions.
5. Verifies key-based authentication.

To use a different address or username:

```powershell
.\scripts\Enable-NucSshAccess.ps1 -NucAddress 10.0.0.110 -UserName billmanh
```

If the script succeeds, continue to [Add an SSH Alias](#add-an-ssh-alias).

If verification fails, use the manual process and troubleshooting steps below.

## Option 2: Set Up the Key Manually

### 1. Create the Key on Windows

In PowerShell:

```powershell
$keyPath = Join-Path $HOME '.ssh\personalstack-nuc'
ssh-keygen -t ed25519 -f $keyPath -C 'personalstack-nuc-access'
```

Press Enter twice when asked for a passphrase if the key must support unattended access.

Do not overwrite the key if `ssh-keygen` reports that it already exists.

### 2. Record the Local Fingerprint

```powershell
ssh-keygen -lf "$keyPath.pub"
```

Example:

```text
256 SHA256:example personalstack-nuc-access (ED25519)
```

The remote fingerprint must match this value after the key is installed.

### 3. Display and Copy the Public Key

```powershell
Get-Content "$keyPath.pub"
```

Copy the entire single line. It begins with `ssh-ed25519` and ends with `personalstack-nuc-access`.

Never copy or share the private key at `$keyPath`.

### 4. Sign In to the NUC with the Password

```powershell
ssh billmanh@10.0.0.110
```

### 5. Add the Public Key on the NUC

On the NUC, run:

```bash
install -d -m 700 ~/.ssh
cat >> ~/.ssh/authorized_keys
```

Paste the public-key line, press Enter, and then press Ctrl+D.

Normalize line endings and permissions:

```bash
sed -i 's/\r$//' ~/.ssh/authorized_keys
chmod 700 ~/.ssh
chmod 600 ~/.ssh/authorized_keys
```

Confirm that the files belong to the Ubuntu user:

```bash
namei -l ~/.ssh/authorized_keys
```

The expected ownership is `billmanh:billmanh`. The expected permissions are:

```text
drwx------ .ssh
-rw------- authorized_keys
```

### 6. Confirm the Remote Fingerprint

On the NUC:

```bash
ssh-keygen -lf ~/.ssh/authorized_keys
```

Confirm that it prints the same SHA256 fingerprint recorded on Windows.

Then exit the password-authenticated session:

```bash
exit
```

### 7. Test Key Authentication from Windows

Open a new PowerShell window and run:

```powershell
ssh -i "$HOME\.ssh\personalstack-nuc" -o IdentitiesOnly=yes billmanh@10.0.0.110
```

Successful key authentication opens a NUC shell without requesting the Ubuntu account password.

## Add an SSH Alias

On Windows, open the SSH client configuration:

```powershell
notepad "$HOME\.ssh\config"
```

Add:

```sshconfig
Host home-nuc-1
    HostName 10.0.0.110
    User billmanh
    IdentityFile ~/.ssh/personalstack-nuc
    IdentitiesOnly yes
```

You can then connect with:

```powershell
ssh home-nuc-1
```

If the Xfinity app later shows a different NUC address, update `HostName` in this file.

## Troubleshooting

### Verify That Windows Is Offering the Key

```powershell
ssh -vv -i "$HOME\.ssh\personalstack-nuc" -o IdentitiesOnly=yes billmanh@10.0.0.110
```

Look for:

```text
Offering public key
Server accepts key
```

If `Offering public key` appears but `Server accepts key` does not, continue with the server checks below.

### Check the Effective SSH Server Configuration

On the NUC:

```bash
sudo sshd -T -C user=billmanh,host=home-nuc-1,addr=10.0.0.98 \
  | grep -E '^(pubkeyauthentication|authorizedkeysfile|authorizedkeyscommand|strictmodes|pubkeyacceptedalgorithms|authenticationmethods) '
```

Replace `10.0.0.98` with the Windows computer's current IP address.

At minimum, confirm:

```text
pubkeyauthentication yes
authorizedkeysfile .ssh/authorized_keys .ssh/authorized_keys2
```

### Watch the Server Log During a Login Attempt

On the NUC:

```bash
sudo journalctl -u ssh -f
```

Leave that command running. From a second Windows PowerShell window, retry the verbose SSH command:

```powershell
ssh -vv -i "$HOME\.ssh\personalstack-nuc" -o IdentitiesOnly=yes billmanh@10.0.0.110
```

The NUC log should identify rejected permissions, an alternate authorized-key path, or another server policy.

Press Ctrl+C on the NUC to stop following the log.

### Validate SSH Configuration Before Restarting It

If an SSH server setting is changed, validate it first:

```bash
sudo sshd -t
```

No output means the configuration is valid. Only then restart SSH:

```bash
sudo systemctl restart ssh
```

Keep the current password-authenticated session open until a separate key-authenticated connection succeeds.

## Remove This Key Later

On the NUC:

```bash
sed -i '\|personalstack-nuc-access$|d' ~/.ssh/authorized_keys
```

On Windows:

```powershell
Remove-Item "$HOME\.ssh\personalstack-nuc", "$HOME\.ssh\personalstack-nuc.pub"
```
