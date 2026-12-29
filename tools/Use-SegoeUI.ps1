#requires -Version 5.1
<#
.SYNOPSIS
Enable a private local font for one installed copy of Encounter Coordinator.
.DESCRIPTION
Close WoW first. Use only a TTF you are licensed to copy for this installation
on this PC. The default is Windows Segoe UI. Never share the font or your
modified installation. Give other players the original release ZIP.
.EXAMPLE
.\tools\Use-SegoeUI.ps1 -AddonPath 'C:\Games\World of Warcraft\_forever_\Interface\AddOns\EncounterCoordinator'
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][ValidateNotNullOrEmpty()][string]$AddonPath,
    [ValidateNotNullOrEmpty()][string]$FontPath = [IO.Path]::Combine([Environment]::GetFolderPath('Fonts'), 'segoeui.ttf')
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Resolve-PrivateFontPath([string]$Path) {
    if ($Path -notmatch '^[a-z]:[\\/][^:*?"<>|]+$' -or $Path -match '[. ](?:[\\/]|$)') {
        throw "Use an absolute local path without parent traversal or streams. Received $Path"
    }
    $full = [IO.Path]::GetFullPath($Path).TrimEnd('\')
    $root = [IO.Path]::GetPathRoot($full)
    if ([IO.DriveInfo]::new($root).DriveType -notin 'Fixed', 'Removable', 'Ram') {
        throw "A local disk is required for $full"
    }
    $part = $root
    foreach ($name in $full.Substring($root.Length).Split('\')) {
        $part = [IO.Path]::Combine($part, $name)
        try { $flags = [IO.File]::GetAttributes($part) }
        catch [IO.FileNotFoundException], [IO.DirectoryNotFoundException] { break }
        if ($flags -band [IO.FileAttributes]::ReparsePoint) {
            throw "Links and junctions are unsupported. Check $part"
        }
    }
    return $full
}

$addon = Resolve-PrivateFontPath $AddonPath
if ($addon -notmatch '\\Interface\\AddOns\\EncounterCoordinator$' -or -not [IO.Directory]::Exists($addon)) {
    throw 'Select the installed Interface\AddOns\EncounterCoordinator folder.'
}
$toc = Resolve-PrivateFontPath "$addon\EncounterCoordinator.toc"
$config = Resolve-PrivateFontPath "$addon\FontConfig.lua"
$canvas = Resolve-PrivateFontPath "$addon\Canvas.lua"
$destination = Resolve-PrivateFontPath "$addon\Media\Fonts\segoeui.ttf"
$manifest = [IO.File]::ReadAllLines($toc)
if ($manifest -cnotcontains '## Title: Encounter Coordinator' -or
    $manifest -cnotcontains '## SavedVariablesPerCharacter: EncounterCoordinatorDB' -or
    $manifest -cnotcontains 'FontConfig.lua' -or
    $manifest.IndexOf('Canvas.lua') -le $manifest.IndexOf('FontConfig.lua') -or
    -not [IO.File]::Exists($canvas) -or -not [IO.Directory]::Exists("$addon\Media")) {
    throw 'This folder does not contain a supported Encounter Coordinator installation.'
}

$original = [Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes($config))
$newline = if ($original.Contains("`r")) { "`r`n" } else { "`n" }
$disabled = @(
    '-- Local font selection only. No font files are distributed with this addon.'
    'local _,EC=...'
    'EC.useSegoeUI=false'
    ''
) -join $newline
$enabled = $disabled.Replace('false', 'true')
if (-not $original.Equals($disabled) -and -not $original.Equals($enabled)) {
    throw 'Unrecognized FontConfig.lua. Restore the original file before installing a font.'
}
foreach ($file in $config, $destination) {
    if ([IO.File]::Exists($file) -and (Get-Item -LiteralPath $file -Force).LinkType -eq 'HardLink') {
        throw "Refusing a hard-linked destination. Check $file"
    }
}

$source = Resolve-PrivateFontPath $FontPath
if (-not [IO.File]::Exists($source) -or [IO.Path]::GetExtension($source) -ine '.ttf') {
    throw 'Choose a local TrueType font with -FontPath.'
}
$reader = [IO.BinaryReader]::new([IO.File]::OpenRead($source))
try {
    if ($reader.ReadUInt32() -ne 0x00000100) { throw 'Expected a TrueType font.' }
} finally { $reader.Dispose() }
Add-Type -AssemblyName System.Drawing
$fonts = [Drawing.Text.PrivateFontCollection]::new()
try {
    $fonts.AddFontFile($source)
    if ($fonts.Families.Length -eq 0) { throw 'Windows could not read the font.' }
} finally { $fonts.Dispose() }

$digest = (Get-FileHash -LiteralPath $source -Algorithm SHA256).Hash
$present = [IO.File]::Exists($destination)
if ($present -and (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash -ne $digest) {
    throw 'Media\Fonts\segoeui.ttf already contains a different file. It was left unchanged.'
}
if ($present -and $original.Equals($enabled)) {
    Write-Output 'Local font already enabled. Never share the font or this installation.'
    return
}
if (-not $PSCmdlet.ShouldProcess($addon, 'Install and enable the private local font')) { return }

if (-not $present) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destination))
    [IO.File]::Copy($source, $destination, $false)
}
if ((Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash -ne $digest) {
    throw 'The installed font did not match the original. FontConfig.lua was left unchanged.'
}
if ($original.Equals($disabled)) {
    $pending = [IO.Path]::Combine($addon, [IO.Path]::GetRandomFileName())
    $stream = [IO.File]::Open($pending, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($enabled)
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Dispose()
        if (-not $original.Equals([Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes($config)))) {
            throw 'FontConfig.lua changed during setup. It was left unchanged.'
        }
        [IO.File]::Replace($pending, $config, [NullString]::Value)
    } finally {
        $stream.Dispose()
        if ([IO.File]::Exists($pending)) { Remove-Item -LiteralPath $pending }
    }
}
Write-Output 'Local font enabled. Restart WoW. Never share the font or this installation.'
