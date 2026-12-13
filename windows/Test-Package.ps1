# Integration check exclusively for a disposable GitHub Actions Windows runner.
[CmdletBinding()]
param()
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or $env:OS -ne 'Windows_NT') {
    throw 'Run this installation test only on a disposable GitHub Actions Windows runner.'
}

$destination = Join-Path ([Environment]::GetFolderPath('LocalApplicationData')) 'Programs\Parrot'
if (Test-Path -LiteralPath $destination) { throw 'Test refuses to touch an existing Parrot installation.' }
$scratch = Join-Path ([IO.Path]::GetTempPath()) ('parrot-package-test-' + [Guid]::NewGuid().ToString('N'))
$fixtures = Join-Path ([IO.Path]::GetTempPath()) ('parrot-package-fixtures-' + [Guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $scratch
$null = New-Item -ItemType Directory -Path $fixtures
$created = $false

function Get-TreeHashes([string] $Root) {
    $result = @{}
    $prefix = [IO.Path]::GetFullPath($Root).TrimEnd('\') + '\'
    foreach ($file in @(Get-ChildItem -LiteralPath $Root -File -Recurse | Sort-Object FullName)) {
        $relative = $file.FullName.Substring($prefix.Length).Replace('\', '/')
        $result[$relative] = (Get-FileHash -Algorithm SHA256 -LiteralPath $file.FullName).Hash
    }
    return $result
}

try {
    $archive = Join-Path $PSScriptRoot 'build\parrot-windows-x64-preview.zip'
    $expected = (Get-Content -LiteralPath "$archive.sha256" -Raw).Split(' ')[0]
    if ($expected -cnotmatch '^[a-f0-9]{64}$') { throw 'Invalid archive checksum file.' }
    if ((Get-FileHash -Algorithm SHA256 -LiteralPath $archive).Hash.ToLowerInvariant() -cne $expected) { throw 'Archive hash mismatch.' }
    Expand-Archive -LiteralPath $archive -DestinationPath $scratch

    # Simulate an installed schema-1 preview and prove the schema-2 installer
    # upgrades it transactionally without a manual delete.
    $null = New-Item -ItemType Directory -Force -Path $destination
    foreach ($name in @('Install.ps1', 'Parrot.exe', 'README.md')) {
        Copy-Item -LiteralPath (Join-Path $scratch $name) -Destination (Join-Path $destination $name)
    }
    $legacyHashes = @{}
    foreach ($name in @('Install.ps1', 'Parrot.exe', 'README.md')) {
        $legacyHashes[$name] = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $destination $name)).Hash.ToLowerInvariant()
    }
    @{ product = 'Parrot.Windows'; schema = 1; files = $legacyHashes } |
        ConvertTo-Json -Depth 3 | Set-Content -Encoding UTF8 -LiteralPath (Join-Path $destination 'package.json')
    $created = $true

    & (Join-Path $scratch 'Install.ps1')
    $installedManifest = Get-Content -LiteralPath (Join-Path $destination 'package.json') -Raw | ConvertFrom-Json
    if ($installedManifest.schema -ne 2 -or ([string] $installedManifest.version) -cne '0.2.1') {
        throw 'Schema-1 installation did not upgrade to schema 2 version 0.2.1.'
    }
    # Replace only the disposable runner fixture with the exact published 0.2.0
    # package. Do not execute the prior installer or any prior executable.
    $priorZip = Join-Path $fixtures 'prior.zip'
    $priorUrl = 'https://github.com/willmather95/parrot/releases/download/windows-v0.2.0/parrot-windows-x64-preview.zip'
    & curl.exe --fail --location --silent --show-error --retry 2 --max-time 300 --output $priorZip $priorUrl
    if ($LASTEXITCODE -ne 0) { throw 'Could not download the prior release fixture.' }
    $priorDigest = 'af0ee661bd7246bc7f3bb8149437edfdb321ff1d15ac4a9057799dd22d15fbbf'
    if ((Get-FileHash -Algorithm SHA256 -LiteralPath $priorZip).Hash.ToLowerInvariant() -cne $priorDigest) {
        throw 'Prior release fixture checksum mismatch.'
    }
    [IO.Directory]::Move($destination, (Join-Path $fixtures 'first-upgrade'))
    Expand-Archive -LiteralPath $priorZip -DestinationPath $destination
    $installedPath = Join-Path $destination 'package.json'
    $previousRelease = Get-Content -LiteralPath $installedPath -Raw | ConvertFrom-Json
    if ($previousRelease.version -cne '0.2.0') { throw 'Unexpected prior package.' }
    & (Join-Path $scratch 'Install.ps1')
    $upgraded = Get-Content -LiteralPath $installedPath -Raw | ConvertFrom-Json
    if ($upgraded.version -cne '0.2.1') { throw 'Previous schema-2 installation did not upgrade.' }
    $candidateHash = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $scratch 'Parrot.exe')).Hash
    if ((Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $destination 'Parrot.exe')).Hash -cne $candidateHash) {
        throw 'Upgrade did not install the current executable.'
    }
    Write-Host 'PASS: published 0.2.0 package upgrades to 0.2.1'
    $before = (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $destination 'Parrot.exe')).Hash
    $process = Start-Process -FilePath (Join-Path $destination 'Parrot.exe') -ArgumentList '--self-test' -Wait -PassThru
    if ($process.ExitCode -ne 0) { throw 'Installed binary self-test failed.' }

    # Exercise two real launches using only a process owned by this disposable runner.
    # No recording is requested. Model initialization may run in the background.
    if (@(Get-Process -Name Parrot -ErrorAction SilentlyContinue).Count -ne 0) {
        throw 'Reopen test refuses to interact with an existing Parrot process.'
    }
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class ParrotReopenWindow {
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr window, int command);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr window);
}
'@
    $owned = Start-Process -FilePath (Join-Path $destination 'Parrot.exe') -PassThru
    $second = $null
    try {
        $deadline = [DateTime]::UtcNow.AddSeconds(60)
        $window = [IntPtr]::Zero
        while ([DateTime]::UtcNow -lt $deadline) {
            $owned.Refresh()
            if ($owned.HasExited) { throw 'Owned Parrot exited before showing its window.' }
            $window = $owned.MainWindowHandle
            if ($window -ne [IntPtr]::Zero -and [ParrotReopenWindow]::IsWindowVisible($window)) { break }
            Start-Sleep -Milliseconds 100
        }
        if ($window -eq [IntPtr]::Zero -or -not [ParrotReopenWindow]::IsWindowVisible($window)) {
            throw 'Owned Parrot did not show a visible window.'
        }
        $null = [ParrotReopenWindow]::ShowWindow($window, 0)
        if ([ParrotReopenWindow]::IsWindowVisible($window)) { throw 'Fixture did not hide the owned window.' }
        $second = Start-Process -FilePath (Join-Path $destination 'Parrot.exe') -PassThru
        if (-not $second.WaitForExit(15000) -or $second.ExitCode -ne 0) { throw 'Second Parrot launch did not exit successfully.' }
        $deadline = [DateTime]::UtcNow.AddSeconds(15)
        while ([DateTime]::UtcNow -lt $deadline -and -not [ParrotReopenWindow]::IsWindowVisible($window)) {
            Start-Sleep -Milliseconds 100
        }
        $owned.Refresh()
        if ($owned.HasExited -or -not [ParrotReopenWindow]::IsWindowVisible($window)) {
            throw 'Second launch did not reveal the original owned Parrot window.'
        }
        Write-Host 'PASS: second launch reopens the original hidden Parrot window without recording'
    } finally {
        foreach ($fixtureProcess in @($second, $owned)) {
            if ($null -ne $fixtureProcess -and -not $fixtureProcess.HasExited) {
                Stop-Process -Id $fixtureProcess.Id -Force
                $null = $fixtureProcess.WaitForExit(15000)
            }
        }
    }

    # An unexpected user file must block an update before the folder is moved.
    $personalFile = Join-Path $destination 'personal-fixture.txt'
    Set-Content -LiteralPath $personalFile -Encoding UTF8 -Value 'preserve me'
    $rejected = $false
    try { & (Join-Path $scratch 'Install.ps1') } catch { $rejected = $true }
    if (-not $rejected -or -not (Test-Path -LiteralPath $personalFile -PathType Leaf)) {
        throw 'An installation containing an extra file was not preserved and rejected.'
    }
    if ((Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $destination 'Parrot.exe')).Hash -cne $before) {
        throw 'Rejected extra-file update changed the installed binary.'
    }
    Remove-Item -LiteralPath $personalFile -Force

    # A valid replacement remains installable.
    & (Join-Path $scratch 'Install.ps1')
    $previousFiles = Get-TreeHashes $destination

    # Inject a fault into a disposable copy after promotion, forcing the actual
    # installer's catch/rollback path. No fault hooks ship in the real installer.
    $installer = Join-Path $scratch 'Install.ps1'
    $manifestPath = Join-Path $scratch 'package.json'
    Copy-Item -LiteralPath $installer -Destination (Join-Path $fixtures 'Install.ps1')
    Copy-Item -LiteralPath $manifestPath -Destination (Join-Path $fixtures 'package.json')
    $originalInstaller = Get-Content -LiteralPath $installer -Raw
    function Set-TestInstaller([string] $content) {
        Set-Content -LiteralPath $installer -Encoding UTF8 -Value $content
        $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
        $installerRecords = @($manifest.files | Where-Object { $_.path -ceq 'Install.ps1' })
        if ($installerRecords.Count -ne 1) { throw 'Installer manifest record is missing or duplicated.' }
        $installerRecords[0].bytes = (Get-Item -LiteralPath $installer).Length
        $installerRecords[0].sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $installer).Hash.ToLowerInvariant()
        $manifest | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $manifestPath -Encoding UTF8
    }

    # A file created during staging must survive and stop the update.
    $stageCheck = '    $null = Read-Manifest $stage $false'
    if (-not $originalInstaller.Contains($stageCheck)) { throw 'Staging anchor changed.' }
    $lateWrite = '    Set-Content -LiteralPath (Join-Path $destination "personal-fixture.txt") -Value "keep"'
    Set-TestInstaller ($originalInstaller.Replace($stageCheck, $stageCheck + "`r`n" + $lateWrite))
    $rejected = $false
    try { & $installer } catch {
        if ($_.Exception.Message -notlike '*additional item: personal-fixture.txt*') { throw }
        $rejected = $true
    }
    if (-not $rejected -or (Get-Content -LiteralPath $personalFile -Raw).Trim() -cne 'keep') {
        throw 'A late addition to the previous installation was not preserved.'
    }
    Remove-Item -LiteralPath $personalFile -Force

    $needle = '    $installed = $true'
    if (-not $originalInstaller.Contains($needle)) { throw 'Rollback fault-injection anchor changed.' }
    $injected = $originalInstaller.Replace($needle, $needle + "`r`n    throw 'Injected post-promotion failure'")
    Set-TestInstaller $injected
    $rolledBack = $false
    try { & $installer } catch {
        if ($_.Exception.Message -notlike '*Injected post-promotion failure*') { throw }
        $rolledBack = $true
    }
    if (-not $rolledBack) { throw 'Injected update failure did not fail.' }
    $afterRollback = Get-TreeHashes $destination
    if ($afterRollback.Count -ne $previousFiles.Count) { throw 'Rollback changed the installed file set.' }
    foreach ($name in $previousFiles.Keys) {
        if (-not $afterRollback.ContainsKey($name) -or $afterRollback[$name] -cne $previousFiles[$name]) {
            throw "Rollback did not restore $name."
        }
    }

    # Restore the extracted source package without rewriting the large model.
    Copy-Item -LiteralPath (Join-Path $fixtures 'Install.ps1') -Destination $installer -Force
    Copy-Item -LiteralPath (Join-Path $fixtures 'package.json') -Destination $manifestPath -Force
    Add-Content -LiteralPath $installer -Value '# corrupted installer fixture'
    $rejected = $false
    try { & $installer } catch { $rejected = $true }
    if (-not $rejected) { throw 'Corrupt installer was accepted.' }

    Copy-Item -LiteralPath (Join-Path $fixtures 'Install.ps1') -Destination $installer -Force
    Copy-Item -LiteralPath (Join-Path $fixtures 'package.json') -Destination $manifestPath -Force
    # A corrupted nested model asset must fail before changing the installation.
    $tokens = Join-Path $scratch 'models\parakeet-tdt-0.6b-v2-int8\tokens.txt'
    Add-Content -LiteralPath $tokens -Value 'corrupted fixture'
    $rejected = $false
    try { & $installer } catch { $rejected = $true }
    if (-not $rejected) { throw 'Corrupt nested package file was accepted.' }
    if ((Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $destination 'Parrot.exe')).Hash -cne $before) {
        throw 'Corrupt update changed the installed binary.'
    }
    Write-Host 'PASS: schema-1 upgrade, recursive checksums, extra-file preservation, installation, installed self-test, update, forced rollback, and corrupt-update preservation'
} finally {
    if ($created -and (Test-Path -LiteralPath $destination)) { Remove-Item -LiteralPath $destination -Recurse -Force }
    if (Test-Path -LiteralPath $scratch) { Remove-Item -LiteralPath $scratch -Recurse -Force }
    if (Test-Path -LiteralPath $fixtures) { Remove-Item -LiteralPath $fixtures -Recurse -Force }
}
