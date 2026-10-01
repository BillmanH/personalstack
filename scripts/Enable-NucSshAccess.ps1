[CmdletBinding()]
param(
    [string]$NucAddress = '10.0.0.110',
    [string]$UserName = 'billmanh',
    [string]$KeyPath = (Join-Path $HOME '.ssh\personalstack-nuc')
)

$ErrorActionPreference = 'Stop'

foreach ($command in @('ssh', 'ssh-keygen')) {
    if (-not (Get-Command $command -ErrorAction SilentlyContinue)) {
        throw "Required command '$command' was not found. Install the Windows OpenSSH Client and try again."
    }
}

$keyDirectory = Split-Path -Parent $KeyPath
$publicKeyPath = "$KeyPath.pub"

if (-not (Test-Path -LiteralPath $keyDirectory)) {
    New-Item -ItemType Directory -Path $keyDirectory | Out-Null
}

if ((Test-Path -LiteralPath $publicKeyPath) -and -not (Test-Path -LiteralPath $KeyPath)) {
    throw "Public key '$publicKeyPath' exists without its private key. Specify a different -KeyPath or restore the private key."
}

if (-not (Test-Path -LiteralPath $KeyPath)) {
    Write-Host "Creating SSH key at '$KeyPath'..."
    & ssh-keygen -q -t ed25519 -N '""' -C 'personalstack-nuc-access' -f $KeyPath
    if ($LASTEXITCODE -ne 0) {
        throw "ssh-keygen failed with exit code $LASTEXITCODE."
    }
}

if (-not (Test-Path -LiteralPath $publicKeyPath)) {
    $derivedPublicKey = & ssh-keygen -y -f $KeyPath
    if ($LASTEXITCODE -ne 0) {
        throw "Unable to derive the public key from '$KeyPath'."
    }

    "$derivedPublicKey personalstack-nuc-access" | Set-Content -LiteralPath $publicKeyPath -Encoding ascii
}

$publicKey = (Get-Content -LiteralPath $publicKeyPath -Raw).Trim()
if ($publicKey -notmatch '^ssh-(ed25519|rsa|ecdsa-[^\s]+)\s+\S+') {
    throw "'$publicKeyPath' does not contain a valid OpenSSH public key."
}

$destination = "$UserName@$NucAddress"
$encodedPublicKey = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes($publicKey))
$installCommand = @'
set -eu
umask 077
mkdir -p "$HOME/.ssh"
key=$(printf '%s' '__PUBLIC_KEY_BASE64__' | base64 --decode)
temp_file=$(mktemp "$HOME/.ssh/authorized_keys.XXXXXX")
trap 'rm -f "$temp_file"' EXIT
if [ -f "$HOME/.ssh/authorized_keys" ]; then
    tr -d '\r' < "$HOME/.ssh/authorized_keys" > "$temp_file"
fi
grep -qxF "$key" "$temp_file" || printf '%s\n' "$key" >> "$temp_file"
chmod 700 "$HOME/.ssh"
chmod 600 "$temp_file"
mv "$temp_file" "$HOME/.ssh/authorized_keys"
trap - EXIT
'@.Replace('__PUBLIC_KEY_BASE64__', $encodedPublicKey)
$installCommand = $installCommand.Replace("`r`n", "`n").Replace("`r", '')
$encodedInstallCommand = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($installCommand))
$remoteCommand = "printf '%s' '$encodedInstallCommand' | base64 --decode | bash"

Write-Host "Authorizing the key on '$destination'. Enter the NUC password when prompted..."
& ssh -o ConnectTimeout=10 $destination $remoteCommand
if ($LASTEXITCODE -ne 0) {
    throw "Key authorization failed with exit code $LASTEXITCODE."
}

Write-Host 'Verifying key-based access...'
& ssh -i $KeyPath -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=10 $destination 'printf "Connected to %s as %s\n" "$(hostname)" "$(whoami)"'
if ($LASTEXITCODE -ne 0) {
    throw "The key was installed, but key-based authentication could not be verified."
}

Write-Host "SSH access is ready. Private key: '$KeyPath'"
