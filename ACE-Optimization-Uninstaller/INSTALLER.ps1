#requires -Version 5.1
<#
  ACE Online Optimization Mod - single EXE setup
  English UI. One window: INSTALL + UNINSTALL.
  Backups live in %APPDATA%\ACE-Optimization-Mod so UNINSTALL always works,
  even from a fresh extraction of the EXE.
#>
param(
    [ValidateSet("Gui","Install","Uninstall","UninstallFull")][string]$Mode = "Gui",
    [switch]$Silent,
    [string]$UninstBackup = '',
    [string]$Game = ''          # portable: elle secilen oyun klasoru
)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$Root      = Split-Path -Parent $MyInvocation.MyCommand.Path
$PartsDir  = Join-Path $Root 'parts'
$StateDir  = Join-Path $Root 'state'
$ArpSrc    = Join-Path $Root 'tools\ARPatcher.exe'

# persistent state (survives re-extraction of the EXE)
$BackupDir = Join-Path $Root 'originals'      # pristine files (restore source, never overwritten)
$SnapshotDir = Join-Path $Root 'backup'       # user-state backup (informational)
$Manifest  = Join-Path $Root 'state\installed.json'
$Embedded  = Join-Path $StateDir 'packaged-files.txt'



# our mod folder names inside _mods (written at build time)
$ModNamesFile = Join-Path $StateDir 'mod-folders.txt'
$OurMods = @()
if (Test-Path $ModNamesFile) {
    $OurMods = @(Get-Content $ModNamesFile | Where-Object { $_.Trim() } | ForEach-Object { $_.Trim() })
}

# files CREATED by the mod that have no original in the game (part 72-plasma-colors
# copies) -> originals/ has nothing for them, so they are DELETED on uninstall.
$CreatedByMod = @(
    'Res-Eff\06514141.obj', 'Res-Eff\06514142.obj', 'Res-Eff\06514143.obj',
    'Res-Eff\06514144.obj', 'Res-Eff\06514145.obj', 'Res-Eff\06514146.obj',
    'Res-Eff\06514147.obj', 'Res-Eff\06514148.obj', 'Res-Eff\06514149.obj'
)

function L($m) { Write-Host $m }

# --- water .dat flag restore (part 19-water) --------------------------------
# Older builds of this mod cleared the per-tile dwWaterType flag (1 -> 0) in
# normal maps to stop drawing the water plane.  That also switches off the
# client's own water detection, so the player falls through the water.  It is
# undone: the patch file is now used ONLY to put the flag back to 1, never to
# clear it again.  Nothing is shipped for the .dat files themselves.
$WaterPatchFile = Join-Path $PartsDir '19-water\patch\water-flags.bin'
$script:WaterPatchOk = $false
if (Test-Path $WaterPatchFile) {
    try {
        if (-not ('WaterFlags' -as [type])) {
            Add-Type -Language CSharp -TypeDefinition @'
using System;
using System.IO;
using System.Text;
public static class WaterFlags {
    public static string Run(string root, string patchFile, bool zero) {
        if (!File.Exists(patchFile)) return "no patch";
        byte[] p = File.ReadAllBytes(patchFile);
        int n = BitConverter.ToInt32(p, 0);
        int off = 4; int files = 0;
        for (int f = 0; f < n; f++) {
            int plen = BitConverter.ToUInt16(p, off); off += 2;
            string rel = Encoding.UTF8.GetString(p, off, plen); off += plen;
            uint baseOff = BitConverter.ToUInt32(p, off); off += 4;
            uint tileCount = BitConverter.ToUInt32(p, off); off += 4;
            int bmLen = BitConverter.ToInt32(p, off); off += 4;
            int bmStart = off; off += bmLen;
            string path = Path.Combine(root, rel);
            if (!File.Exists(path)) continue;
            byte[] data = File.ReadAllBytes(path);
            byte val = zero ? (byte)0 : (byte)1;
            for (uint i = 0; i < tileCount; i++) {
                if ((p[bmStart + (int)(i >> 3)] & (1 << (int)(i & 7))) != 0) {
                    long o = (long)baseOff + (long)i * 24;
                    if (o + 3 < data.Length) {
                        data[o] = val; data[o + 1] = 0; data[o + 2] = 0; data[o + 3] = 0;
                    }
                }
            }
            File.WriteAllBytes(path, data);
            files++;
        }
        return files + " files";
    }
}
'@
        }
        $script:WaterPatchOk = $true
    } catch { L "   ! water patch helper unavailable: $($_.Exception.Message)" }
}
function Invoke-WaterFlags([string]$game, [bool]$zero) {
    if (-not $script:WaterPatchOk) { return }
    try {
        $r = [WaterFlags]::Run($game, $WaterPatchFile, $zero)
        if ($zero) { L "   water plane removed in normal maps ($r)" }
        else       { L "   water flags restored ($r)" }
    } catch { L "   ! water patch failed: $($_.Exception.Message)" }
}

function Get-DefaultGamePaths {
    $c = New-Object System.Collections.ArrayList
    foreach ($k in @('HKLM:\SOFTWARE\WOW6432Node\Suba Games\ACEonline',
                     'HKLM:\SOFTWARE\Suba Games\ACEonline',
                     'HKCU:\SOFTWARE\Suba Games\ACEonline')) {
        try { $p = (Get-ItemProperty -Path $k -ErrorAction Stop).InstallPath
              if ($p) { [void]$c.Add($p) } } catch {}
    }
    # hiz icin sadece en olasi iki konum
    foreach ($b in @("$env:LOCALAPPDATA\Suba Games\ACEonline",
                     'C:\Program Files\Suba Games\ACEonline')) {
        [void]$c.Add($b)
    }
    $c | Select-Object -Unique
}
function Test-GameFolder([string]$p) {
    if (-not $p -or -not (Test-Path -LiteralPath $p)) { return $false }
    (Test-Path -LiteralPath (Join-Path $p 'ACEonline.atm'))
}
function Find-GameFolder {
    foreach ($p in Get-DefaultGamePaths) { if (Test-GameFolder $p) { return $p } }
    # kayitli konum
    $saved = Join-Path $Root 'state\game.txt'
    if (Test-Path $saved) { $v = (Get-Content $saved -Raw).Trim()
                            if (Test-GameFolder $v) { return $v } }
    $null
}
function Select-GameFolder {
    # portable: otomatik yakalama calismazsa kullanici klasoru kendisi secer
    try { [void][System.Windows.Forms.Application]::EnableVisualStyles() } catch {}
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Select the ACE Online folder (the one that contains ACEonline.atm)'
    $dlg.ShowNewFolderButton = $false
    try {
        $first = Get-DefaultGamePaths | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        if ($first) { $dlg.SelectedPath = $first }
    } catch {}
    if ($dlg.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return '' }
    $dlg.SelectedPath
}

function Resolve-GameFolder([string]$given) {
    # 1) -Game ile verilen  2) otomatik yakalama  3) kayitli konum  4) kullaniciya sor
    if ($given -and (Test-GameFolder $given)) { return $given }
    $auto = Find-GameFolder
    if ($auto) { return $auto }
    foreach ($i in 1..3) {
        $pick = Select-GameFolder
        if (-not $pick) { L "folder selection cancelled"; exit 3 }
        if (Test-GameFolder $pick) {
            New-Item -ItemType Directory -Force -Path $StateDir | Out-Null
            Set-Content -LiteralPath (Join-Path $StateDir 'game.txt') -Value $pick -Encoding UTF8
            return $pick
        }
        [void][System.Windows.Forms.MessageBox]::Show(
            "That folder does not contain ACEonline.atm." + [Environment]::NewLine +
            "Pick the folder that holds the game files.", "ACE Online Optimization Mod",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Warning)
    }
    L "invalid game folder"; exit 2
}

function Get-Parts {
    if (-not (Test-Path $PartsDir)) { return @() }
    Get-ChildItem $PartsDir -Directory | Sort-Object Name | ForEach-Object {
        $d = Join-Path $_.FullName 'description.txt'
        $t = if (Test-Path $d) { (Get-Content $d -Raw).Trim() } else { '' }
        [pscustomobject]@{ Name = $_.Name; Path = $_.FullName; Desc = $t }
    }
}

# parts that are ON by default; anything else is optional and must be ticked
$script:SafeParts = @('01-','02-','03-','04-','05-','07-','13-','15-','18g-','18h-','19-','20-','22-','23-','24-','27-','26-','30-','32-','33-','34-','34b-','36-','39-','41-','42-','48b-','49-','50-','51-','52-','55-','60-','61-','62-','63-','64-','65-','66-','67-','68-','69-','70-','72-','73-','74-','75-','76-','77-','78-','79-','80-','81-','82-','83-','84-','85-','86-','87-','88-','89-','90-','91-','92-','93-','94-','95-','96-','97-','98-')

$script:Items = New-Object System.Collections.ArrayList

function Backup([string]$game, [string]$rel) {
    $t = Join-Path $game $rel
    if (-not (Test-Path -LiteralPath $t)) {
        [void]$script:Items.Add([pscustomobject]@{ rel = $rel; existed = $false }); return
    }
    $d = Join-Path $SnapshotDir $rel
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $d) | Out-Null
    Copy-Item -LiteralPath $t -Destination $d -Force
    [void]$script:Items.Add([pscustomobject]@{ rel = $rel; existed = $true })
}

function Copy-PartFiles([string]$game, [string]$part) {
    $mods  = Join-Path $part 'mods'
    $files = Join-Path $part 'files'
    if (Test-Path $mods) {
        $dst = Join-Path $game '_mods'
        New-Item -ItemType Directory -Force -Path $dst | Out-Null
        Get-ChildItem $mods -Directory | ForEach-Object {
            $rel = "_mods\$($_.Name)"
            Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $game $rel) -Recurse -Force
            L "   + $rel"
        }
    }
    # optional backup list: files whose ORIGINAL is too big to ship.  A copy is
    # kept in <game>\_aceopt_backup\ before it gets overwritten; UNINSTALL
    # moves that copy back (see the sweep at the start of Do-Uninstall).
    $bkList = Join-Path $part 'backup.txt'
    $bkSet = @{}
    if (Test-Path $bkList) {
        foreach ($line in (Get-Content $bkList)) {
            $r2 = $line.Trim()
            if ($r2 -and -not $r2.StartsWith('#')) { $bkSet[$r2.ToLower()] = $true }
        }
    }
    if (Test-Path $files) {
        Get-ChildItem $files -Recurse -File | ForEach-Object {
            $rel = $_.FullName.Substring($files.Length + 1)
            try {
                if ($bkSet.ContainsKey($rel.ToLower())) {
                    $src = Join-Path $game $rel
                    $dst2 = Join-Path (Join-Path $game '_aceopt_backup') $rel
                    if ((Test-Path -LiteralPath $src) -and -not (Test-Path -LiteralPath $dst2)) {
                        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dst2) | Out-Null
                        Copy-Item -LiteralPath $src -Destination $dst2 -Force
                    }
                }
                Backup $game $rel
                $t = Join-Path $game $rel
                New-Item -ItemType Directory -Force -Path (Split-Path -Parent $t) | Out-Null
                Copy-Item -LiteralPath $_.FullName -Destination $t -Force
                L "   + $rel"
            } catch { L "   ! skipped $rel ($($_.Exception.Message))" }
        }
    }
    # optional delete list: one relative path per line ('#' = comment).
    # The file is removed from the game folder; UNINSTALL restores it from originals/.
    $delList = Join-Path $part 'delete.txt'
    if (Test-Path $delList) {
        foreach ($line in (Get-Content $delList)) {
            $rel = $line.Trim()
            if (-not $rel -or $rel.StartsWith('#')) { continue }
            try {
                $t = Join-Path $game $rel
                $had = Test-Path -LiteralPath $t
                [void]$script:Items.Add([pscustomobject]@{ rel = $rel; existed = $had })
                if ($had) { Remove-Item -LiteralPath $t -Force; L "   - $rel" }
            } catch { L "   ! skipped delete $rel ($($_.Exception.Message))" }
        }
    }
    # optional move list: files too big to keep a packaged copy of (map backdrop
    # containers).  They are MOVED into <game>\_aceopt_backup\ and UNINSTALL
    # moves them back, so nothing has to be shipped and no disk is wasted.
    $movList = Join-Path $part 'move.txt'
    if (Test-Path $movList) {
        foreach ($line in (Get-Content $movList)) {
            $rel = $line.Trim()
            if (-not $rel -or $rel.StartsWith('#')) { continue }
            try {
                $t = Join-Path $game $rel
                if (-not (Test-Path -LiteralPath $t)) { continue }
                $d = Join-Path (Join-Path $game '_aceopt_backup') $rel
                New-Item -ItemType Directory -Force -Path (Split-Path -Parent $d) | Out-Null
                Move-Item -LiteralPath $t -Destination $d -Force
                [void]$script:Items.Add([pscustomobject]@{ rel = $rel; existed = $true; moved = $true })
                L "   > $rel"
            } catch { L "   ! skipped move $rel ($($_.Exception.Message))" }
        }
    }
}

function Invoke-ArPatcher([string]$game) {
    if (-not (Test-Path $ArpSrc)) { L "   ARPatcher not bundled - skipped"; return $false }
    $dst = Join-Path $game 'ARPatcher.exe'
    $weCopied = $false
    if (-not (Test-Path $dst)) {
        Copy-Item -LiteralPath $ArpSrc -Destination $dst -Force; $weCopied = $true
        L "   ARPatcher.exe placed temporarily"
    }
    L "   applying (hidden)..."
    # ARPatcher waits for Enter; feeding it through cmd works, direct stdin locks it.
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = 'cmd.exe'
    $psi.Arguments = '/c echo. | "' + $dst + '"'
    $psi.WorkingDirectory = $game
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $p = [System.Diagnostics.Process]::Start($psi)
    $p.WaitForExit()
    L "   ARPatcher finished (exit $($p.ExitCode))"
    if ($weCopied) { Remove-Item -LiteralPath $dst -Force -ErrorAction SilentlyContinue
                     L "   ARPatcher.exe removed again" }
    $true
}

function Remove-OurModFolders([string]$game) {
    foreach ($n in $OurMods) {
        $p = Join-Path $game "_mods\$n"
        if (Test-Path $p) { Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue
                            L "   removed _mods\$n" }
    }
}

# ------------------------------------------------------------------ install
function Restore-BackupDir([string]$game) {
    # anything parked in _aceopt_backup (files moved instead of shipped)
    $bd = Join-Path $game '_aceopt_backup'
    $mv = 0
    if (Test-Path $bd) {
        Get-ChildItem $bd -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
            $rel = $_.FullName.Substring($bd.Length + 1)
            $t = Join-Path $game $rel
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $t) | Out-Null
            Move-Item -LiteralPath $_.FullName -Destination $t -Force
            $mv++
        }
        Remove-Item $bd -Recurse -Force -ErrorAction SilentlyContinue
    }
    $mv
}

function Do-Install([string]$game, $sel) {
    $script:Items.Clear()
    # leftovers of a previous install (e.g. files the new version no longer ships)
    # are restored/deleted first, so an update never keeps stale modified files
    $prev = Restore-BackupDir $game
    if ($prev -gt 0) { L "   previous installation cleaned up ($prev file(s) restored)" }
    Invoke-WaterFlags $game $false     # reset to pristine first (idempotent)
    $modsExisted = Test-Path (Join-Path $game '_mods')

    $modsPath = Join-Path $game '_mods'
    $tempMods = Join-Path $game ('_mods-USER-' + (Get-Date -Format 'yyyyMMdd-HHmmss'))
    $moved = $false
    if ($modsExisted) {
        $u = Get-ChildItem $modsPath -Force
        if ($u | Select-Object -First 1) {
            New-Item -ItemType Directory -Force -Path $tempMods | Out-Null
            foreach ($x in $u) { Move-Item -LiteralPath $x.FullName -Destination $tempMods -Force }
            $moved = $true
            L "   your own _mods content moved aside"
        }
    }

    $modFolders = New-Object System.Collections.ArrayList
    $pi = 0
    foreach ($p in $sel) {
        $pi++
        if ($script:Pb) { $script:Pb.Value = 5 + [int](35 * $pi / [Math]::Max(1,$sel.Count)); $script:Stl.Text = "Copying $pi / $($sel.Count): $($p.Name)"; [System.Windows.Forms.Application]::DoEvents() }
        L "Part: $($p.Name)"
        Copy-PartFiles $game $p.Path
        $mp = Join-Path $p.Path 'mods'
        if (Test-Path $mp) {
            foreach ($d in (Get-ChildItem $mp -Directory)) { [void]$modFolders.Add($d.Name) }
        }
    }

    if ($script:Pb) { $script:Pb.Value = 50; $script:Stl.Text = 'Applying modifications (ARPatcher)...'; [System.Windows.Forms.Application]::DoEvents() }
    $ran = Invoke-ArPatcher $game

    if ($script:Pb) { $script:Pb.Value = 85; $script:Stl.Text = 'Cleaning up...'; [System.Windows.Forms.Application]::DoEvents() }
    # remove our folders again - leave _mods exactly as we found it
    foreach ($n in $modFolders) {
        $p = Join-Path $game "_mods\$n"
        if (Test-Path $p) { Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue }
    }
    if ($moved) {
        if (-not (Test-Path $modsPath)) { New-Item -ItemType Directory -Force -Path $modsPath | Out-Null }
        foreach ($x in Get-ChildItem $tempMods -Force) {
            Move-Item -LiteralPath $x.FullName -Destination $modsPath -Force
        }
        Remove-Item $tempMods -Recurse -Force -ErrorAction SilentlyContinue
        L "   your own mods restored"
    } else {
        # _mods did not exist before -> remove it again
        if (-not $modsExisted -and (Test-Path $modsPath)) {
            $left = Get-ChildItem $modsPath -Force
            if (-not ($left | Select-Object -First 1)) {
                Remove-Item $modsPath -Recurse -Force -ErrorAction SilentlyContinue
                L "   _mods removed again (it did not exist before)"
            }
        }
    }

    [pscustomobject]@{
        game = $game; installedAt = (Get-Date).ToString('s')
        items = $script:Items; modFolders = @($modFolders)
        ranArpatcher = $ran
    } | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $Manifest -Encoding UTF8
    
    L "   state saved to $Manifest"
}

# ------------------------------------------------------------------ uninstall
function Do-Uninstall([string]$game) {
    Invoke-WaterFlags $game $false     # restore .dat water flags
    # 1) her zaman _mods icinde bizim klasorlerimizi sil
    Remove-OurModFolders $game
    if (Test-Path $Manifest) { Remove-OurModFolders $game }   # ikinci gecis: emniyet

    $mv = Restore-BackupDir $game
    if ($mv -gt 0) { L "   restored (moved back) $mv" }

    $res = 0; $del = 0
    $restore = @{}

    if (Test-Path $Manifest) {

        $st = Get-Content $Manifest -Raw | ConvertFrom-Json

        foreach ($it in $st.items) { $restore[$it.rel] = $it.existed }

    }

    # pakete gomulu liste HER ZAMAN birlestirilir (eksik dosyalar icin)

    if (Test-Path $Embedded) {

        $ek = 0

        foreach ($line in Get-Content $Embedded) {

            $r = $line.Trim()

            if ($r -and -not $restore.ContainsKey($r)) { $restore[$r] = (Test-Path -LiteralPath (Join-Path $BackupDir $r)); $ek++ }

        }

        if ($ek -gt 0) { L "   packaged list merged: +$ek" }

    }
    if ($restore.Count -eq 0) { L "   nothing to restore"; return @{ok=$true;res=0;del=0} }

    foreach ($rel in $restore.Keys) {
        $t = Join-Path $game $rel
        $src = Join-Path $BackupDir $rel
        if ((Test-Path $src)) {
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $t) | Out-Null
            Copy-Item -LiteralPath $src -Destination $t -Force; $res++
        } elseif (-not $restore[$rel]) {
            # only delete files WE created; never remove something that was
            # already there before the install (no original shipped for those)
            if (Test-Path $t) {
                Remove-Item -LiteralPath $t -Recurse -Force -ErrorAction SilentlyContinue; $del++
            }
        }
    }
    # extra restore source used by the standalone UNINSTALLER (big files we do
    # not ship with the installer, e.g. the 512x512 map ground textures).
    if ($UninstBackup -and (Test-Path -LiteralPath $UninstBackup)) {
        $ex = 0
        Get-ChildItem -LiteralPath $UninstBackup -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
            $rel = $_.FullName.Substring($UninstBackup.Length + 1)
            $t = Join-Path $game $rel
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $t) | Out-Null
            Copy-Item -LiteralPath $_.FullName -Destination $t -Force
            $res++; $ex++
        }
        if ($ex -gt 0) { L "   restored from uninstaller backup: $ex" }
    }
    # ---------------------------------------------------------------
    # TABLOLAR (Res-Eff\effectinfo.inf / objectinfo.inf): ARPatcher'in kayit
    # override'lari effectinfo.inf'in DOSYA BOYUTUNU degistirmez (objectinfo.inf
    # ise degistirir). Bu yuzden "boyut farkliysa" onarimi effectinfo.inf'i geri
    # getirmez; tablolar packaged-files listesinde de yoktur. v175/v176 dahil
    # TUM efekt override'larini kaldirmak icin iki tabloyu originals/'ten HER
    # ZAMAN geri yukle.
    # ---------------------------------------------------------------
    foreach ($rel in @('Res-Eff\effectinfo.inf', 'Res-Eff\objectinfo.inf')) {
        $src = Join-Path $BackupDir $rel
        $t = Join-Path $game $rel
        if ((Test-Path -LiteralPath $src) -and (Test-Path -LiteralPath $t)) {
            Copy-Item -LiteralPath $src -Destination $t -Force
            $res++
            L "   table restored: $rel"
        }
    }
    # ---------------------------------------------------------------
    # TAM ONARIM: manifest ne derse desin, elimizdeki TUM orijinal
    # kopyalari (originals/ + uback/) oyunun uzerine yaz. Eski
    # kurulumlardan kalan bayat dosyalar boylece temizlenir.
    # ---------------------------------------------------------------
    $fix = 0
    if (Test-Path $BackupDir) {
        Get-ChildItem $BackupDir -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
            $rel = $_.FullName.Substring($BackupDir.Length + 1)
            $t = Join-Path $game $rel
            if (Test-Path -LiteralPath $t) {
                if ((Get-Item -LiteralPath $t).Length -ne $_.Length) {
                    Copy-Item -LiteralPath $_.FullName -Destination $t -Force; $fix++
                }
            }
        }
    }
    if ($UninstBackup -and (Test-Path -LiteralPath $UninstBackup)) {
        Get-ChildItem -LiteralPath $UninstBackup -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object {
            $rel = $_.FullName.Substring($UninstBackup.Length + 1)
            $t = Join-Path $game $rel
            if (Test-Path -LiteralPath $t) {
                if ((Get-Item -LiteralPath $t).Length -ne $_.Length) {
                    Copy-Item -LiteralPath $_.FullName -Destination $t -Force; $fix++
                }
            }
        }
    }
    if ($fix -gt 0) { L "   full repair: $fix stale file(s) put back" }

    # mod-created files (new plasma colour containers) -> delete them
    foreach ($rel in $CreatedByMod) {
        $t = Join-Path $game $rel
        if (Test-Path -LiteralPath $t) {
            Remove-Item -LiteralPath $t -Force -ErrorAction SilentlyContinue
            $del++
        }
    }

    L "   restored $res, removed $del"
    Invoke-ArPatcher $game | Out-Null
    if (Test-Path $Manifest) { Remove-Item $Manifest -Force -ErrorAction SilentlyContinue }
    @{ok=$true;res=$res;del=$del}
}

# ------------------------------------------------------------------ silent
if ($Silent) {
    if ($Mode -eq 'Install') {
        $game = Resolve-GameFolder $Game
        if (-not $game) { L "game folder not found"; exit 2 }
        $def = @(Get-Parts | Where-Object { $n = $_.Name; @($script:SafeParts | Where-Object { $n.StartsWith($_) }).Count -gt 0 })
        Do-Install $game $def; L "INSTALL OK"; exit 0
    } else {
        $game = Resolve-GameFolder $Game
        if (-not $game) { L "game folder not found"; exit 2 }
        if ($Mode -eq 'UninstallFull' -and -not $UninstBackup) {
            $UninstBackup = Join-Path $Root 'uback'
        }
        # ---- uninstall penceresi (konsol yok)
        Add-Type -AssemblyName System.Windows.Forms, System.Drawing
        $uf = New-Object System.Windows.Forms.Form
        $uf.Text = 'ACE Online Optimization Mod'
        $uf.Size = New-Object System.Drawing.Size(460, 150)
        $uf.StartPosition = 'CenterScreen'
        $uf.FormBorderStyle = 'FixedSingle'
        $uf.MaximizeBox = $false; $uf.MinimizeBox = $false
        $uf.TopMost = $false
        $ul = New-Object System.Windows.Forms.Label
        $ul.Text = 'Uninstalling, please wait...'; $ul.SetBounds(20, 22, 400, 22)
        $ul.Font = New-Object System.Drawing.Font('Segoe UI', 10)
        $uf.Controls.Add($ul)
        $up = New-Object System.Windows.Forms.ProgressBar
        $up.SetBounds(20, 55, 405, 18); $up.Style = 'Marquee'; $up.MarqueeAnimationSpeed = 30
        $uf.Controls.Add($up)
        $uf.Show(); $uf.Refresh()
        [System.Windows.Forms.Application]::DoEvents()

        $r = Do-Uninstall $game

        $ul.Text = if ($r.ok) { 'Uninstalled, restoring files finished.' } else { 'Finished with errors.' }
        $up.Style = 'Blocks'; $up.Value = 100
        [System.Windows.Forms.Application]::DoEvents()
        Start-Sleep -Milliseconds 400
        $uf.Close()
        if ($r.ok) {
            L "UNINSTALL OK"; exit 0
        } else {
            L "UNINSTALL FAILED"; exit 3
        }
    }
}

# ------------------------------------------------------------------ GUI (uninstaller penceresi)
# Kucuk pencere: oyun klasoru yolu (otomatik bulunursa dolu; bulunamazsa BOS
# birakilir -> kullanici "Browse..." ile secer), "Uninstall" ve "Close".
if ($Mode -eq 'UninstallFull' -and -not $UninstBackup) {
    $UninstBackup = Join-Path $Root 'uback'
}

$form = New-Object System.Windows.Forms.Form
$form.Text = 'ACE Online Optimization Mod - Uninstall'
$form.Size = New-Object System.Drawing.Size(620, 310)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false
$form.TopMost = $false
$form.ShowInTaskbar = $true

$t = New-Object System.Windows.Forms.Label
$t.Text = 'Uninstall ACE Online Optimization Mod'
$t.Font = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)
$t.SetBounds(15, 12, 580, 24); $form.Controls.Add($t)

$s = New-Object System.Windows.Forms.Label
$s.Text = 'Pick the game folder, then press UNINSTALL. Every original file is put back.'
$s.ForeColor = [System.Drawing.Color]::DimGray
$s.SetBounds(15, 38, 580, 20); $form.Controls.Add($s)

$lg = New-Object System.Windows.Forms.Label
$lg.Text = 'ACE Online folder:'; $lg.SetBounds(15, 70, 110, 20); $form.Controls.Add($lg)

$txt = New-Object System.Windows.Forms.TextBox
$txt.SetBounds(130, 68, 370, 22); $form.Controls.Add($txt)

$b2 = New-Object System.Windows.Forms.Button
$b2.Text = 'Browse...'; $b2.SetBounds(508, 67, 90, 25); $form.Controls.Add($b2)

$ld = New-Object System.Windows.Forms.Label
$ld.SetBounds(130, 96, 470, 20); $ld.Text = ''
$ld.ForeColor = [System.Drawing.Color]::DimGray; $form.Controls.Add($ld)

$log = New-Object System.Windows.Forms.TextBox
$log.SetBounds(15, 124, 583, 84); $log.Multiline = $true
$log.ScrollBars = 'Vertical'; $log.ReadOnly = $true
$log.Font = New-Object System.Drawing.Font('Consolas', 8); $form.Controls.Add($log)

$pb = New-Object System.Windows.Forms.ProgressBar
$pb.SetBounds(15, 214, 583, 14); $pb.Style = 'Blocks'
$form.Controls.Add($pb)

$bu = New-Object System.Windows.Forms.Button
$bu.Text = 'Uninstall'; $bu.SetBounds(428, 236, 170, 26)
$bu.Font = New-Object System.Drawing.Font('Segoe UI', 9, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($bu)

$bc = New-Object System.Windows.Forms.Button
$bc.Text = 'Close'; $bc.SetBounds(338, 236, 80, 26)
$bc.Add_Click({ $form.Close() }); $form.Controls.Add($bc)

$script:UninstallResult = ''   # '' = kapatildi / iptal, 'ok' = uninstalled

$form.Add_Shown({
    $form.Activate(); $form.BringToFront(); $form.Focus()
    $auto = Find-GameFolder
    if ($auto) {
        $txt.Text = $auto
        $ld.Text = 'Found automatically.'
        $ld.ForeColor = [System.Drawing.Color]::ForestGreen
    } else {
        $txt.Text = ''
        $ld.Text = 'Not found automatically - press "Browse..." and select the folder that contains ACEonline.atm.'
        $ld.ForeColor = [System.Drawing.Color]::Firebrick
    }
})

$b2.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Select the ACE Online folder (the one that contains ACEonline.atm)'
    $dlg.ShowNewFolderButton = $false
    try {
        $first = Get-DefaultGamePaths | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
        if ($first) { $dlg.SelectedPath = $first }
    } catch {}
    if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
        $txt.Text = $dlg.SelectedPath
        if (Test-GameFolder $dlg.SelectedPath) {
            $ld.Text = 'Folder OK.'; $ld.ForeColor = [System.Drawing.Color]::ForestGreen
        } else {
            $ld.Text = 'That folder does not contain ACEonline.atm.'; $ld.ForeColor = [System.Drawing.Color]::Firebrick
        }
    }
})

$bu.Add_Click({
    $game = $txt.Text.Trim()
    if (-not (Test-GameFolder $game)) {
        if (-not $game) {
            $msg = "No game folder selected.`r`n`r`nPress `"Browse...`" and select the folder that contains ACEonline.atm."
        } else {
            $msg = "ACEonline.atm was not found in:`r`n$game`r`n`r`nPress `"Browse...`" and select the folder that contains ACEonline.atm."
        }
        [System.Windows.Forms.MessageBox]::Show($form, $msg, 'ACE Online Optimization Mod', 'OK', 'Warning') | Out-Null
        return
    }
    $bu.Enabled = $false; $bc.Enabled = $false; $b2.Enabled = $false
    $ld.Text = 'Uninstalling, please wait...'; $ld.ForeColor = [System.Drawing.Color]::DimGray
    $pb.Style = 'Marquee'; $pb.MarqueeAnimationSpeed = 30
    $log.Clear()
    [System.Windows.Forms.Application]::DoEvents()
    $ok = $false
    try {
        $sw = New-Object System.IO.StringWriter
        $old = [Console]::Out; [Console]::SetOut($sw)
        try { $r = Do-Uninstall $game } finally { [Console]::SetOut($old) }
        $log.AppendText($sw.ToString())
        $ok = [bool]$r.ok
    } catch {
        $log.AppendText("ERROR: $_`r`n")
    }
    $pb.Style = 'Blocks'; $pb.Value = 100
    [System.Windows.Forms.Application]::DoEvents()
    if ($ok) {
        $script:UninstallResult = 'ok'
        [System.Windows.Forms.MessageBox]::Show($form,
            "ACE Online Optimization Mod has been uninstalled successfully.`r`n`r`nAll replaced files were put back and everything the mod added is gone.",
            'ACE Online Optimization Mod', 'OK', 'Information') | Out-Null
        $form.Close()
    } else {
        [System.Windows.Forms.MessageBox]::Show($form,
            "The uninstaller finished with errors.`r`n`r`nClose ACE Online and try again.",
            'ACE Online Optimization Mod', 'OK', 'Error') | Out-Null
        $bu.Enabled = $true; $bc.Enabled = $true; $b2.Enabled = $true
        $ld.Text = 'Finished with errors.'; $ld.ForeColor = [System.Drawing.Color]::Firebrick
    }
})

[void]$form.ShowDialog()

if ($script:UninstallResult -eq 'ok') { exit 0 }
exit 3
