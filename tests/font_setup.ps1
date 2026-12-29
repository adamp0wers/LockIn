#requires -Version 5.1
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$setup = Join-Path $PSScriptRoot '..\tools\Use-SegoeUI.ps1'
$windowsFont = [IO.Path]::Combine([Environment]::GetFolderPath('Fonts'), 'segoeui.ttf')
$sourceHash = (Get-FileHash -LiteralPath $windowsFont).Hash
$temp = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd('\')
$leaf = 'ec-font-test-' + [Guid]::NewGuid().ToString('N')
$root = [IO.Path]::Combine($temp, $leaf)
$lf = [string][char]10
$disabled = @(
    '-- Local font selection only. No font files are distributed with this addon.'
    'local _,EC=...'
    'EC.useSegoeUI=false'
    ''
) -join $lf
$manifest = @(
    '## Title: Encounter Coordinator'
    '## SavedVariablesPerCharacter: EncounterCoordinatorDB'
    'FontConfig.lua'
    'Canvas.lua'
) -join $lf

function New-FontFixture([string]$Case, [string]$ConfigText=$disabled) {
    $path = [IO.Path]::Combine($root, $Case, 'Interface\AddOns\EncounterCoordinator')
    [void][IO.Directory]::CreateDirectory("$path\Media")
    [IO.File]::WriteAllText("$path\EncounterCoordinator.toc", $manifest)
    [IO.File]::WriteAllText("$path\Canvas.lua", '-- fixture')
    if ($ConfigText) { [IO.File]::WriteAllText("$path\FontConfig.lua", $ConfigText) }
    return $path
}

function Assert-FontResult([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

function Assert-FontRefusal([scriptblock]$Operation, [string]$Case) {
    try { & $Operation | Out-Null }
    catch { return }
    throw "Unexpected acceptance of $Case"
}

[void](New-Item -ItemType Directory -Path $root)
try {
    $addon = New-FontFixture 'local game [test]'
    $config = "$addon\FontConfig.lua"
    $file = "$addon\Media\Fonts\segoeui.ttf"
    & $setup -AddonPath $addon -WhatIf
    Assert-FontResult (-not [IO.Directory]::Exists("$addon\Media\Fonts")) 'WhatIf created a directory'
    Assert-FontResult ([IO.File]::ReadAllText($config).Equals($disabled)) 'WhatIf changed the config'
    & $setup -AddonPath $addon | Out-Null
    Assert-FontResult ((Get-FileHash -LiteralPath $file).Hash -eq $sourceHash) 'Font copy mismatch'
    Assert-FontResult ([IO.File]::ReadAllText($config).Equals($disabled.Replace('false','true'))) 'Flag was not enabled'
    $stamp = [datetime]::UtcNow.AddDays(-2)
    foreach ($item in $config, $file) { [IO.File]::SetLastWriteTimeUtc($item, $stamp) }
    & $setup -AddonPath $addon | Out-Null
    foreach ($item in $config, $file) {
        Assert-FontResult ([IO.File]::GetLastWriteTimeUtc($item) -eq $stamp) 'Repeat setup rewrote a file'
    }
    Assert-FontResult ([IO.File]::ReadAllText("$addon\Canvas.lua") -ceq '-- fixture') 'Canvas changed'
    Assert-FontResult ([IO.File]::ReadAllText("$addon\EncounterCoordinator.toc").Equals($manifest)) 'Manifest changed'

    $crlf = $disabled.Replace($lf, [Environment]::NewLine)
    $alternate = New-FontFixture 'explicit font' $crlf
    & $setup -AddonPath $alternate -FontPath $file | Out-Null
    Assert-FontResult ([IO.File]::ReadAllText("$alternate\FontConfig.lua").Equals($crlf.Replace('false','true'))) 'Line endings changed'
    Assert-FontResult ((Get-FileHash -LiteralPath "$alternate\Media\Fonts\segoeui.ttf").Hash -eq $sourceHash) 'Explicit source mismatch'

    $other = [IO.Directory]::CreateDirectory("$root\unrelated").FullName
    [IO.File]::WriteAllText("$other\keep.txt", 'unchanged')
    Assert-FontRefusal { & $setup -AddonPath $other } 'unrelated folder'
    Assert-FontRefusal { & $setup -AddonPath "$root\missing\Interface\AddOns\EncounterCoordinator" } 'missing installation'
    Assert-FontRefusal { & $setup -AddonPath "$other\..\local game [test]\Interface\AddOns\EncounterCoordinator" } 'traversal'
    $wrong = New-FontFixture 'wrong addon'
    [IO.File]::WriteAllText("$wrong\EncounterCoordinator.toc", $manifest.Replace('Coordinator', 'Other'))
    Assert-FontRefusal { & $setup -AddonPath $wrong } 'unrelated manifest'
    $modified = New-FontFixture 'custom config' ($disabled + '-- keep')
    Assert-FontRefusal { & $setup -AddonPath $modified } 'unknown config'
    Assert-FontResult ([IO.File]::ReadAllText("$modified\FontConfig.lua").Equals($disabled + '-- keep')) 'Unknown config overwritten'

    $bad = New-FontFixture 'bad source'
    [IO.File]::WriteAllBytes("$root\invalid.ttf", [byte[]](0,1,0,0,0,0,0,0))
    Assert-FontRefusal { & $setup -AddonPath $bad -FontPath "$root\invalid.ttf" } 'invalid font'
    Assert-FontRefusal { & $setup -AddonPath $bad -FontPath "$root\missing.ttf" } 'missing font'
    $different = New-FontFixture 'existing font'
    [void][IO.Directory]::CreateDirectory("$different\Media\Fonts")
    [IO.File]::WriteAllText("$different\Media\Fonts\segoeui.ttf", 'private file')
    Assert-FontRefusal { & $setup -AddonPath $different } 'existing different font'
    Assert-FontResult ([IO.File]::ReadAllText("$different\Media\Fonts\segoeui.ttf") -ceq 'private file') 'Existing font overwritten'
    Assert-FontResult ([IO.File]::ReadAllText("$different\FontConfig.lua").Equals($disabled)) 'Invalid font enabled'

    $linked = New-FontFixture 'junction'
    $junction = "$linked\Media\Fonts"
    [void](New-Item -ItemType Junction -Path $junction -Target $other)
    try { Assert-FontRefusal { & $setup -AddonPath $linked } 'junction to unrelated data' }
    finally { [IO.Directory]::Delete($junction, $false) }
    $shared = New-FontFixture 'shared config' ''
    [IO.File]::WriteAllText("$other\original.lua", $disabled)
    [void](New-Item -ItemType HardLink -Path "$shared\FontConfig.lua" -Target "$other\original.lua")
    Assert-FontRefusal { & $setup -AddonPath $shared } 'hard-linked config'
    foreach ($path in $wrong, $modified, $bad, $linked, $shared) {
        Assert-FontResult (-not [IO.Directory]::Exists("$path\Media\Fonts")) 'Rejected installation created a font folder'
    }
    Assert-FontResult ([IO.Directory]::GetFileSystemEntries($other).Length -eq 2) 'Unexpected files in unrelated folder'
    Assert-FontResult ([IO.File]::ReadAllText("$other\keep.txt") -ceq 'unchanged') 'Unrelated data changed'
    Assert-FontResult ([IO.File]::ReadAllText("$other\original.lua").Equals($disabled)) 'Unrelated linked data changed'
    Assert-FontResult ((Get-FileHash -LiteralPath $windowsFont).Hash -eq $sourceHash) 'Source font changed'
} finally {
    $resolved = (Resolve-Path -LiteralPath $root).ProviderPath
    if ($resolved -ne $root -or [IO.Path]::GetDirectoryName($resolved) -ne $temp -or
        [IO.Path]::GetFileName($resolved) -ne $leaf -or
        ([IO.File]::GetAttributes($resolved) -band [IO.FileAttributes]::ReparsePoint) -or
        [IO.Directory]::Exists("$resolved\junction\Interface\AddOns\EncounterCoordinator\Media\Fonts")) {
        throw "Unsafe fixture cleanup path. Inspect $root"
    }
    Remove-Item -LiteralPath $resolved -Recurse -Force
}
Write-Output 'PASS  Local font setup, no-op rerun, invalid input, link safety and fixture cleanup'
