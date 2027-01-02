<#
.SYNOPSIS
  Install PobBot CLI (`pob.exe`) on Windows (x86_64) with mandatory SHA-256 verification.

.DESCRIPTION
  Downloads the requested (or latest) GitHub Release zip and SHA256SUMS.txt over
  HTTPS (enforcing HTTPS on every redirect with timeouts), verifies the SHA-256
  digest before reading/extracting (fail-closed), pre-validates zip entries and
  extracts ONLY `pob-<ver>-<target>/pob.exe` (anti Zip-Slip), installs atomically
  to %LOCALAPPDATA%\PobBot\bin\pob.exe, idempotently updates HKCU\Environment Path
  preserving REG_EXPAND_SZ, and runs `pob desktop install` when supported unless
  -NoDesktop is specified.

.PARAMETER Version
  Optional release version (e.g. v0.1.0 or 0.1.0). Defaults to POBBOT_VERSION or latest release.

.PARAMETER Repo
  GitHub repository slug (default: POBBOT_REPO or ruskalong/pobbot).

.PARAMETER InstallDir
  Rooted target installation directory (default: POBBOT_INSTALL_DIR or %LOCALAPPDATA%\PobBot\bin).

.PARAMETER NoDesktop
  Skip running `pob desktop install` even if supported.

.PARAMETER NoModifyPath
  Do not modify the user PATH environment variable.
#>
[CmdletBinding()]
param(
    [string]$Version = $env:POBBOT_VERSION,
    [string]$Repo = $(if ($env:POBBOT_REPO) { $env:POBBOT_REPO } else { 'ruskalong/pobbot' }),
    [string]$InstallDir = $(if ($env:POBBOT_INSTALL_DIR) { $env:POBBOT_INSTALL_DIR } elseif ($env:LOCALAPPDATA) { Join-Path -Path $env:LOCALAPPDATA -ChildPath 'PobBot\bin' } else { '' }),
    [switch]$NoDesktop,
    [switch]$NoModifyPath
)

$ErrorActionPreference = 'Stop'

# Enforce TLS 1.2+ on Windows PowerShell 5.1 (never downgrade to SSL3/TLS1.0/1.1).
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 -bor [Net.SecurityProtocolType]::Tls13
} catch {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
}

Add-Type -AssemblyName System.IO.Compression.FileSystem

function Write-Log {
    param([string]$Message)
    Write-Host "[pobbot] $Message"
}

function Test-ValidRepo {
    param([string]$Slug)
    if ($Slug -notmatch '\A[A-Za-z0-9._-]+/[A-Za-z0-9._-]+\z') {
        throw "Invalid GitHub repo slug: $Slug"
    }
    $parts = $Slug -split '/'
    if ($parts.Count -ne 2 -or $parts[0] -ceq '.' -or $parts[0] -ceq '..' -or $parts[1] -ceq '.' -or $parts[1] -ceq '..') {
        throw "Invalid GitHub repo slug segment ('.' or '..' forbidden): $Slug"
    }
}

function Test-ValidInstallDir {
    param([string]$Dir)
    if ([string]::IsNullOrWhiteSpace($Dir)) {
        throw "InstallDir must not be empty (is LOCALAPPDATA set?)."
    }
    if (-not [System.IO.Path]::IsPathRooted($Dir)) {
        throw "InstallDir must be a rooted absolute path: $Dir"
    }
    if ($Dir -match '[\x00-\x1F\x7F;]') {
        throw "InstallDir contains forbidden control characters, newlines, or ';': $Dir"
    }
}

function Get-WindowsTarget {
    $arch = $null
    try {
        $arch = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
    } catch {
        $arch = $env:PROCESSOR_ARCHITECTURE
    }

    switch -Regex ($arch) {
        '\A(X64|AMD64)\z' { return 'x86_64-pc-windows-msvc' }
        default { throw "Unsupported Windows architecture: $arch (currently only x86_64 is published)." }
    }
}

function Invoke-HttpsRequest {
    param(
        [string]$Uri,
        [string]$OutFile = '',
        [int]$TimeoutSec = 300,
        [int]$MaxRedirects = 10
    )

    $current = [Uri]$Uri
    for ($hop = 0; $hop -le $MaxRedirects; $hop++) {
        if ($current.Scheme -cne 'https') {
            throw "Refusing non-HTTPS URL: $current"
        }

        $req = [System.Net.HttpWebRequest]::Create($current)
        $req.Method = 'GET'
        $req.AllowAutoRedirect = $false
        $req.Timeout = $TimeoutSec * 1000
        $req.ReadWriteTimeout = $TimeoutSec * 1000
        $req.UserAgent = 'pobbot-installer'

        $resp = $null
        try {
            $resp = [System.Net.HttpWebResponse]$req.GetResponse()
            $code = [int]$resp.StatusCode
            if ($code -in @(301, 302, 303, 307, 308)) {
                $loc = $resp.Headers['Location']
                if ([string]::IsNullOrWhiteSpace($loc)) {
                    throw "Redirect ($code) missing Location header from $current"
                }
                $current = New-Object System.Uri($current, $loc)
                if ($current.Scheme -cne 'https') {
                    throw "Refusing non-HTTPS redirect target: $current"
                }
                continue
            }

            if ($code -lt 200 -or $code -ge 300) {
                throw "HTTP $code fetching $current"
            }

            $stream = $resp.GetResponseStream()
            try {
                if (-not [string]::IsNullOrEmpty($OutFile)) {
                    $fs = [System.IO.File]::Open($OutFile, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
                    try {
                        $stream.CopyTo($fs)
                    } finally {
                        $fs.Dispose()
                    }
                    return $current.AbsoluteUri
                } else {
                    $reader = New-Object System.IO.StreamReader($stream, [System.Text.Encoding]::UTF8)
                    try {
                        return $reader.ReadToEnd()
                    } finally {
                        $reader.Dispose()
                    }
                }
            } finally {
                if ($stream) { $stream.Dispose() }
            }
        } finally {
            if ($resp) { $resp.Dispose() }
        }
    }
    throw "Too many redirects (>$MaxRedirects) fetching $Uri"
}

function Resolve-LatestTag {
    param([string]$Slug)
    $apiUrl = "https://api.github.com/repos/$Slug/releases/latest"
    $body = Invoke-HttpsRequest -Uri $apiUrl -TimeoutSec 30
    $release = $body | ConvertFrom-Json
    if (-not $release -or [string]::IsNullOrWhiteSpace($release.tag_name)) {
        throw "Could not resolve latest release tag for $Slug."
    }
    return [string]$release.tag_name
}

function Test-Sha256Sums {
    param(
        [string]$SumsPath,
        [string]$ArchiveName,
        [string]$ArchivePath
    )

    $foundDigests = New-Object System.Collections.Generic.List[string]
    foreach ($rawLine in (Get-Content -LiteralPath $SumsPath -Encoding UTF8)) {
        $line = $rawLine.TrimEnd("`r")
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        if ($line -match '\A([0-9a-fA-F]{64})\s+\*?(\./)?(.+)\z') {
            $digest = $Matches[1].ToLowerInvariant()
            $name = $Matches[3]
            if ($name -ceq $ArchiveName) {
                $foundDigests.Add($digest)
            }
        }
    }

    if ($foundDigests.Count -eq 0) {
        throw "No SHA-256 entry found for $ArchiveName in SHA256SUMS.txt (fail-closed)."
    }
    if ($foundDigests.Count -gt 1) {
        throw "Ambiguous SHA-256 entries ($($foundDigests.Count)) found for $ArchiveName in SHA256SUMS.txt (fail-closed)."
    }

    $expected = $foundDigests[0]
    $actual = (Get-FileHash -LiteralPath $ArchivePath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actual -cne $expected) {
        throw "SHA-256 verification FAILED for $ArchiveName! expected=$expected actual=$actual"
    }
    Write-Log "SHA-256 verified: $ArchiveName"
}

function Expand-SingleBinaryFromZip {
    param(
        [string]$ArchivePath,
        [string]$ExtractDir,
        [string]$PkgDir,
        [string]$BinaryName
    )

    $extractBase = [System.IO.Path]::GetFullPath($ExtractDir).TrimEnd([System.IO.Path]::DirectorySeparatorChar, [System.IO.Path]::AltDirectorySeparatorChar)
    $extractRoot = $extractBase + [System.IO.Path]::DirectorySeparatorChar
    $expectedEntryUnix = "$PkgDir/$BinaryName"
    $targetEntry = $null
    $matchCount = 0

    $zip = [System.IO.Compression.ZipFile]::OpenRead($ArchivePath)
    try {
        foreach ($entry in $zip.Entries) {
            $rawName = $entry.FullName
            if ([string]::IsNullOrEmpty($rawName) -or ($rawName -match '[\x00-\x1F\x7F]')) {
                throw "Refusing zip archive with empty or control-character entry name."
            }
            if ([System.IO.Path]::IsPathRooted($rawName) -or $rawName.StartsWith('/') -or $rawName.StartsWith('\') -or ($rawName -match '\A[A-Za-z]:')) {
                throw "Refusing zip archive with rooted entry path: $rawName"
            }

            $normName = $rawName -replace '\\', '/'
            if ($normName -match '(^|/)\.\.(/|$)') {
                throw "Refusing zip archive with path traversal ('..'): $rawName"
            }

            # Reject POSIX symlink mode (0xA000 in upper 16 bits) and Windows reparse-point attribute (0x0400).
            $unixFileType = ($entry.ExternalAttributes -shr 16) -band 0xF000
            if ($unixFileType -eq 0xA000) {
                throw "Refusing zip archive containing POSIX symlink: $rawName"
            }
            if (($entry.ExternalAttributes -band 0x0400) -ne 0) {
                throw "Refusing zip archive containing reparse point: $rawName"
            }

            $relWin = $normName -replace '/', [System.IO.Path]::DirectorySeparatorChar
            $resolved = [System.IO.Path]::GetFullPath((Join-Path -Path $extractRoot -ChildPath $relWin))
            if (-not $resolved.StartsWith($extractRoot, [StringComparison]::OrdinalIgnoreCase)) {
                throw "Refusing zip entry escaping extraction root: $rawName"
            }

            if ((-not $normName.EndsWith('/')) -and ($normName -ceq $expectedEntryUnix)) {
                $targetEntry = $entry
                $matchCount++
            }
        }

        if ($matchCount -ne 1 -or $null -eq $targetEntry) {
            throw "Expected exactly 1 entry '$expectedEntryUnix' in zip archive, found $matchCount (fail-closed)."
        }

        $destParent = Join-Path -Path $extractBase -ChildPath $PkgDir
        New-Item -ItemType Directory -Force -Path $destParent | Out-Null
        $destFile = Join-Path -Path $destParent -ChildPath $BinaryName
        [System.IO.Compression.ZipFileExtensions]::ExtractToFile($targetEntry, $destFile, $true)
        return $destFile
    } finally {
        if ($zip) { $zip.Dispose() }
    }
}

function Send-EnvironmentSettingChange {
    try {
        if (-not ('PobBotInstaller.NativeMethods' -as [type])) {
            Add-Type -Namespace 'PobBotInstaller' -Name 'NativeMethods' -MemberDefinition @'
[DllImport("user32.dll", SetLastError = true, CharSet = CharSet.Auto)]
public static extern IntPtr SendMessageTimeout(
    IntPtr hWnd,
    uint Msg,
    UIntPtr wParam,
    string lParam,
    uint fuFlags,
    uint uTimeout,
    out UIntPtr lpdwResult);
'@
        }
        $result = [UIntPtr]::Zero
        [void][PobBotInstaller.NativeMethods]::SendMessageTimeout(
            [IntPtr]0xffff,
            0x001A,
            [UIntPtr]::Zero,
            'Environment',
            0x0002,
            5000,
            [ref]$result
        )
    } catch {
        # Non-fatal: new terminals still reload HKCU\Environment.
    }
}

function Format-NormalizedDir {
    param([string]$Dir)
    $trimmed = $Dir.TrimEnd('\')
    if ($trimmed -match '\A[A-Za-z]:\z') {
        return "$trimmed\"
    }
    return $trimmed
}

function Add-UserPathIdempotent {
    param([string]$Dir)
    $normalizedTarget = Format-NormalizedDir -Dir $Dir

    $envKey = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment', (-not $NoModifyPath))
    if ($null -eq $envKey) {
        throw "Could not open HKCU:\Environment registry key."
    }
    try {
        $hasExisting = $false
        $valueKind = [Microsoft.Win32.RegistryValueKind]::ExpandString
        foreach ($name in $envKey.GetValueNames()) {
            if ($name.Equals('Path', [StringComparison]::OrdinalIgnoreCase)) {
                $hasExisting = $true
                $valueKind = $envKey.GetValueKind('Path')
                break
            }
        }

        $rawUserPath = ''
        if ($hasExisting) {
            $rawUserPath = [string]$envKey.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
        }

        $entries = $rawUserPath -split ';' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
        $alreadyPresent = $false
        foreach ($entry in $entries) {
            if ((Format-NormalizedDir -Dir $entry).Equals($normalizedTarget, [StringComparison]::OrdinalIgnoreCase)) {
                $alreadyPresent = $true
                break
            }
        }

        if ($alreadyPresent) {
            Write-Log "PATH already contains $Dir"
        } elseif ($NoModifyPath) {
            Write-Log "Add $Dir to your PATH to run 'pob' directly."
        } else {
            $updated = if ([string]::IsNullOrWhiteSpace($rawUserPath)) {
                $Dir
            } else {
                "$rawUserPath;$Dir"
            }
            $envKey.SetValue('Path', $updated, $valueKind)
            Send-EnvironmentSettingChange
            Write-Log "Added $Dir to user PATH (preserving $valueKind; open a new terminal to pick it up everywhere)."
        }
    } finally {
        $envKey.Dispose()
    }

    # Keep current session usable immediately.
    $sessionEntries = ($env:Path -split ';') | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    $inSession = $false
    foreach ($entry in $sessionEntries) {
        if ((Format-NormalizedDir -Dir $entry).Equals($normalizedTarget, [StringComparison]::OrdinalIgnoreCase)) {
            $inSession = $true
            break
        }
    }
    if (-not $inSession) {
        $env:Path = "$Dir;$env:Path"
    }
}

Test-ValidRepo -Slug $Repo
Test-ValidInstallDir -Dir $InstallDir
$InstallDir = Format-NormalizedDir -Dir $InstallDir
if ([string]::IsNullOrEmpty($InstallDir)) {
    throw "InstallDir must not resolve to empty path."
}

$target = Get-WindowsTarget

if (-not [string]::IsNullOrWhiteSpace($Version)) {
    $ver = $Version -creplace '^v', ''
    if ($ver -notmatch '\A[0-9]+\.[0-9]+\.[0-9]+([+-][0-9A-Za-z.-]+)?\z') {
        throw "Invalid semver version: $Version"
    }
    $tag = if ($Version.StartsWith('v', [StringComparison]::Ordinal)) { $Version } else { "v$ver" }
} else {
    Write-Log "Resolving latest release from $Repo..."
    $tag = Resolve-LatestTag -Slug $Repo
    $ver = $tag -creplace '^v', ''
    if ($ver -notmatch '\A[0-9]+\.[0-9]+\.[0-9]+([+-][0-9A-Za-z.-]+)?\z') {
        throw "Invalid resolved version tag: $tag"
    }
}

$pkgDir = "pob-$ver-$target"
$archiveName = "$pkgDir.zip"
$baseUrl = "https://github.com/$Repo/releases/download/$tag"
$tempRoot = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath ("pobbot-install-" + [Guid]::NewGuid().ToString('N'))
$destTmp = $null

try {
    New-Item -ItemType Directory -Force -Path $tempRoot | Out-Null
    $archivePath = Join-Path -Path $tempRoot -ChildPath $archiveName
    $sumsPath = Join-Path -Path $tempRoot -ChildPath 'SHA256SUMS.txt'
    $extractDir = Join-Path -Path $tempRoot -ChildPath 'extract'

    Write-Log "Downloading $archiveName ($tag)..."
    [void](Invoke-HttpsRequest -Uri "$baseUrl/$archiveName" -OutFile $archivePath -TimeoutSec 300)
    Write-Log "Downloading SHA256SUMS.txt..."
    [void](Invoke-HttpsRequest -Uri "$baseUrl/SHA256SUMS.txt" -OutFile $sumsPath -TimeoutSec 60)

    # 1) Mandatory integrity verification before reading/extracting archive.
    Test-Sha256Sums -SumsPath $sumsPath -ArchiveName $archiveName -ArchivePath $archivePath

    # 2) Pre-validate zip entries and extract ONLY the single expected binary.
    $binSrc = Expand-SingleBinaryFromZip -ArchivePath $archivePath -ExtractDir $extractDir -PkgDir $pkgDir -BinaryName 'pob.exe'

    if (-not (Test-Path -LiteralPath $binSrc -PathType Leaf)) {
        throw "Expected binary missing after extraction: $pkgDir\pob.exe"
    }
    $binItem = Get-Item -LiteralPath $binSrc
    if ($binItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
        throw "Refusing to install reparse point / symlink: $binSrc"
    }

    New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
    $destBin = Join-Path -Path $InstallDir -ChildPath 'pob.exe'
    if (Test-Path -LiteralPath $destBin) {
        $existingItem = Get-Item -LiteralPath $destBin
        if ($existingItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) {
            throw "Refusing to overwrite reparse point / symlink: $destBin"
        }
    }

    $destTmp = Join-Path -Path $InstallDir -ChildPath (".pob.exe.tmp." + [Guid]::NewGuid().ToString('N'))
    Copy-Item -LiteralPath $binSrc -Destination $destTmp -Force
    Move-Item -LiteralPath $destTmp -Destination $destBin -Force
    $destTmp = $null

    Write-Log "Installed pob.exe to $destBin"
    Add-UserPathIdempotent -Dir $InstallDir

    if (-not $NoDesktop) {
        $prevEap = $ErrorActionPreference
        $desktopExit = 1
        try {
            $ErrorActionPreference = 'Continue'
            & $destBin desktop --help 2>$null | Out-Null
            $desktopExit = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $prevEap
        }
        if ($desktopExit -eq 0) {
            Write-Log "Registering desktop launcher..."
            & $destBin desktop install
            if ($LASTEXITCODE -ne 0) {
                throw "pob desktop install exited with code $LASTEXITCODE"
            }
        } else {
            Write-Log "Note: 'pob desktop' command is not available in this release; skipping launcher setup."
        }
    } else {
        Write-Log "Skipping desktop launcher setup (-NoDesktop)."
    }

    Write-Log "Done! Run 'pob --version' to verify."
} finally {
    if ($destTmp -and (Test-Path -LiteralPath $destTmp)) {
        Remove-Item -Force -LiteralPath $destTmp -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $tempRoot) {
        Remove-Item -Recurse -Force -LiteralPath $tempRoot -ErrorAction SilentlyContinue
    }
}
