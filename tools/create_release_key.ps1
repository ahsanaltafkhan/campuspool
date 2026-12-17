# Creates the CampusPool release signing key and android/key.properties.
# The password is typed here, by you, and is never shown or logged.
# Keep D:\CampusPool-keys backed up (e.g. a USB drive or password manager):
# without this key you can never publish an update to the same app.
$ErrorActionPreference = 'Stop'
$keyDir   = 'D:\CampusPool-keys'
$keyStore = Join-Path $keyDir 'campuspool-release.jks'
$alias    = 'campuspool'
$propsFile = Join-Path $PSScriptRoot '..\android\key.properties'

if (Test-Path $keyStore) { Write-Host "A key already exists at $keyStore - not overwriting it." -ForegroundColor Yellow; exit 1 }
New-Item -ItemType Directory -Force -Path $keyDir | Out-Null

function Read-Plain([string]$prompt) {
  $s = Read-Host -Prompt $prompt -AsSecureString
  $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
  try { [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) } finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
}

do {
  $p1 = Read-Plain 'Choose a key password (at least 8 characters)'
  $p2 = Read-Plain 'Type it again'
  $ok = ($p1 -eq $p2) -and ($p1.Length -ge 8)
  if (-not $ok) { Write-Host 'Passwords did not match or were too short. Try again.' -ForegroundColor Red }
} until ($ok)

$env:CP_KEY_PASS = $p1
try {
  keytool -genkeypair -v -keystore $keyStore -storetype PKCS12 -alias $alias `
    -keyalg RSA -keysize 4096 -validity 10000 `
    -dname 'CN=CampusPool, OU=Mobile, O=CampusPool, L=Islamabad, C=PK' `
    -storepass:env CP_KEY_PASS -keypass:env CP_KEY_PASS | Out-Null
  if ($LASTEXITCODE -ne 0) { throw 'keytool failed' }
  @(
    "storeFile=$($keyStore -replace '\\','/')"
    "storePassword=$p1"
    "keyAlias=$alias"
    "keyPassword=$p1"
  ) | Set-Content -Path $propsFile -Encoding ascii
} finally {
  Remove-Item Env:CP_KEY_PASS -ErrorAction SilentlyContinue
  $p1 = $null; $p2 = $null
}
Write-Host "Release key created: $keyStore" -ForegroundColor Green
Write-Host 'Back up the D:\CampusPool-keys folder and remember the password.' -ForegroundColor Green
'KEY_DONE'
