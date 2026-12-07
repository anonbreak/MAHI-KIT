# lib/uninstall.ps1
# Remove what install.ps1 placed, restore the backup it took, leave the rest alone.

. "$PSScriptRoot\mahi-common.ps1"

$kit = Get-KitRoot
$home_ = Get-OpenCodeHome
$manifest = Join-Path $home_ ".mahi-forge\installed.json"

$backup = $null
$stamps = New-Object System.Collections.Generic.List[string]
if (Test-Path -LiteralPath $manifest) {
    $record = Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json
    $backup = $record.backup
    foreach ($b in @($record.backups)) { if ($b -and ($stamps -notcontains $b)) { $stamps.Add($b) } }
    if ($backup -and ($stamps -notcontains $backup)) { $stamps.Add($backup) }
    Write-Step ("backup " + $backup)
} else {
    Write-Warn2 "no install record; removing the known paths only"
}

$paths = @(
    "persona",
    "chain",
    "commands",
    "agents",
    "plugins\mahi-forge",
    "skills"
)

foreach ($p in $paths) {
    Remove-Tree -Target (Join-Path $home_ $p)
}
Remove-Tree -Target (Join-Path $home_ "mcp.mahi.json")

# Prune parent dirs left empty (plugins when mahi-forge was the only entry).
foreach ($p in $paths) {
    $parent = Split-Path -Parent (Join-Path $home_ $p)
    while ($parent -and ($parent.Length -gt $home_.Length) -and (Test-Path -LiteralPath $parent)) {
        if ((Get-ChildItem -LiteralPath $parent -Force | Measure-Object).Count -eq 0) {
            Remove-Item -LiteralPath $parent -Force
            Write-Ok ("pruned " + $parent)
            $parent = Split-Path -Parent $parent
        } else { break }
    }
}

# Restore anything the backup holds.
if ($backup -and (Test-Path -LiteralPath $backup)) {
    Write-Step "restoring backup"
    Get-ChildItem -LiteralPath $backup -Force | ForEach-Object {
        $dest = Join-Path $home_ $_.Name
        if (Test-Path -LiteralPath $dest) { Remove-Item -LiteralPath $dest -Recurse -Force }
        Move-Item -LiteralPath $_.FullName -Destination $dest
        Write-Ok ("restored " + $_.Name)
    }
}

# Clear every stamp this kit ever made, plus any orphan under .mahi-backup that an
# interrupted install left behind. The tree belongs to the kit; nothing of the user's
# survives in it once the newest stamp has been moved back.
foreach ($s in $stamps) {
    if (Test-Path -LiteralPath $s) {
        Remove-Item -LiteralPath $s -Recurse -Force
        Write-Ok ("removed stamp " + $s)
    }
}
$backupRoot = Join-Path $home_ ".mahi-backup"
if (Test-Path -LiteralPath $backupRoot) {
    Get-ChildItem -LiteralPath $backupRoot -Force | ForEach-Object {
        Write-Warn2 ("pruning orphan stamp " + $_.Name)
        Remove-Item -LiteralPath $_.FullName -Recurse -Force
    }
    if ((Get-ChildItem -LiteralPath $backupRoot -Force | Measure-Object).Count -eq 0) {
        Remove-Item -LiteralPath $backupRoot -Force
        Write-Ok "pruned .mahi-backup"
    }
}

# Drop the empty state dir last.
$state = Join-Path $home_ ".mahi-forge"
if (Test-Path -LiteralPath $state) {
    Remove-Item -LiteralPath $state -Recurse -Force
    Write-Ok ("removed " + $state)
}

Write-Ok "uninstall complete"
exit 0
