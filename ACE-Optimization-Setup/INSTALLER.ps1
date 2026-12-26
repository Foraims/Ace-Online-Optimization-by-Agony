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
    [string]$UninstBackup = ''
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
function Get-Parts {
    if (-not (Test-Path $PartsDir)) { return @() }
    Get-ChildItem $PartsDir -Directory | Sort-Object Name | ForEach-Object {
        $d = Join-Path $_.FullName 'description.txt'
        $t = if (Test-Path $d) { (Get-Content $d -Raw).Trim() } else { '' }
        [pscustomobject]@{ Name = $_.Name; Path = $_.FullName; Desc = $t }
    }
}

# parts that are ON by default; anything else is optional and must be ticked
$script:SafeParts = @('01-','02-','03-','04-','05-','07-','13-','15-','18g-','18h-','19-','20-','22-','23-','24-','27-','26-','32-','33-','34-','34b-','36-','39-','41-','42-','48b-','49-','50-','51-','52-','55-','60-','61-','62-','63-','64-','65-','66-','67-','68-','69-','70-','72-','73-','74-','75-','76-','77-','78-','79-','80-','81-','82-','83-','84-','85-','86-','87-','88-','89-','90-','91-','92-','93-','94-','95-','96-','97-','98-','99-','99z-','99zz-','99zzz-','100-')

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

            if ($r -and -not $restore.ContainsKey($r)) { $restore[$r] = $true; $ek++ }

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

    L "   restored $res, removed $del"
    Invoke-ArPatcher $game | Out-Null
    if (Test-Path $Manifest) { Remove-Item $Manifest -Force -ErrorAction SilentlyContinue }
    @{ok=$true;res=$res;del=$del}
}

# ------------------------------------------------------------------ silent
if ($Silent) {
    if ($Mode -eq 'Install') {
        $game = Find-GameFolder
        if (-not $game) { L "game folder not found"; exit 2 }
        $def = @(Get-Parts | Where-Object { $n = $_.Name; @($script:SafeParts | Where-Object { $n.StartsWith($_) }).Count -gt 0 })
        Do-Install $game $def; L "INSTALL OK"; exit 0
    } else {
        $game = Find-GameFolder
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

# ------------------------------------------------------------------ GUI
$form = New-Object System.Windows.Forms.Form
$form.Text = 'ACE Online Optimization Mod'
$form.Size = New-Object System.Drawing.Size(740, 700)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false
$form.TopMost = $false
$form.ShowInTaskbar = $true

$t = New-Object System.Windows.Forms.Label
$t.Text = 'ACE Online Optimization Mod'
$t.Font = New-Object System.Drawing.Font('Segoe UI', 13, [System.Drawing.FontStyle]::Bold)
$t.SetBounds(15, 12, 700, 26); $form.Controls.Add($t)

$s = New-Object System.Windows.Forms.Label
$s.Text = 'Pick the parts you want, then press INSTALL. To undo everything run ACE-Optimization-Uninstaller.exe.'
$s.ForeColor = [System.Drawing.Color]::DimGray
$s.SetBounds(15, 40, 700, 20); $form.Controls.Add($s)

$lg = New-Object System.Windows.Forms.Label
$lg.Text = 'ACE Online folder:'; $lg.SetBounds(15, 70, 110, 20); $form.Controls.Add($lg)

$txt = New-Object System.Windows.Forms.TextBox
$txt.SetBounds(130, 68, 470, 22); $form.Controls.Add($txt)

$b1 = New-Object System.Windows.Forms.Button
$b1.Text = 'Auto-detect'; $b1.SetBounds(608, 67, 115, 25); $form.Controls.Add($b1)

$b2 = New-Object System.Windows.Forms.Button
$b2.Text = 'Portable...'; $b2.SetBounds(608, 95, 115, 25); $form.Controls.Add($b2)

$ld = New-Object System.Windows.Forms.Label
$ld.SetBounds(130, 97, 470, 20); $ld.Text = 'Not detected yet.'
$ld.ForeColor = [System.Drawing.Color]::DimGray; $form.Controls.Add($ld)

$clb = New-Object System.Windows.Forms.CheckedListBox
$clb.SetBounds(15, 126, 708, 336)
# sadece kutucuga tiklayinca isaretlenir; yaziya tiklayinca sadece secilir
$clb.CheckOnClick = $true
$clb.Font = New-Object System.Drawing.Font('Segoe UI', 9); $form.Controls.Add($clb)
$parts = @()
$safe = $script:SafeParts

# --- kullanici kategorileri (modlar ayni; sadece gruplama) -----------------
# v201: 99zz-final-tune 6 kategori partina bolundu (99zz-final-std/plasma/
# skill/charge/npc/map) -> her kategori kendi son ayarini icerir, 'Final tuning'
# kategorisi kaldirildi. Kategoriler oyuncunun secebilecegi ailelere gore:
# Map / City-hub / Skill / Charge shot / Standard weapon / Advanced weapon
# (plasma) / NPC / P.E.D (pet) / General effects / Low-HP burn effect.
$script:Categories = @(
    [pscustomobject]@{ Name='Map optimization';                     Prefixes=@('18g-','18h-','19-','20-','22-','23-','24-','26-','27-','32-','34-','34b-','36-','90-','99-portal-','99z-','99zzz-sky-','99zz-final-map') },
    [pscustomobject]@{ Name='City / hub optimization';               Prefixes=@('70-','82-','91-','94-','96-','97-','98-') },
    [pscustomobject]@{ Name='Skill optimization';                    Prefixes=@('15-','64-','65-','80-','83-','87-','89-','99zzz-kit-','99zzz-mgear-','99zz-final-skill') },
    [pscustomobject]@{ Name='Charge shot optimization';              Prefixes=@('55-','61-','79-','84-','95-','99zz-final-charge') },
    [pscustomobject]@{ Name='Standard weapon optimization';          Prefixes=@('73-','100-std-','99zzz-std-','99zz-final-std') },
    [pscustomobject]@{ Name='Advanced weapon (plasma) optimization'; Prefixes=@('03-','42-','72-','99zz-final-plasma') },
    [pscustomobject]@{ Name='NPC optimization';                      Prefixes=@('13-','49-','50-','74-','99zzz-npc-','99zz-final-npc') },
    [pscustomobject]@{ Name='P.E.D (pet) optimization';              Prefixes=@('05-','66-') },
    [pscustomobject]@{ Name='General effects optimization';          Prefixes=@('01-','48b-','51-','52-','63-','75-','78-','86-','93-') },
    [pscustomobject]@{ Name='Low-HP burn effect';                    Prefixes=@('99zzz-burn-') }
)
$script:ItemPart = New-Object System.Collections.ArrayList
# liste GUI gorundukten SONRA doldurulur -> pencere aninda acilir
$form.Add_Shown({
    $form.Activate(); $form.BringToFront(); $form.Focus()
    if ($parts.Count -gt 0) { return }
    $stl.Text = 'Looking for the game folder...'
    [System.Windows.Forms.Application]::DoEvents()
    $auto = Find-GameFolder
    if ($auto) {
        $txt.Text = $auto; $ld.Text = 'Found automatically.'
        $ld.ForeColor = [System.Drawing.Color]::ForestGreen
    }
    $stl.Text = 'Collecting parts...'
    [System.Windows.Forms.Application]::DoEvents()
    $script:AllParts = @(Get-Parts)
    $script:CatParts = @{}
    $assigned = @{}
    foreach ($cat in $script:Categories) {
        $list = New-Object System.Collections.ArrayList
        foreach ($p in $script:AllParts) {
            if ($assigned.ContainsKey($p.Name)) { continue }
            foreach ($pre in $cat.Prefixes) {
                if ($p.Name.StartsWith($pre)) { [void]$list.Add($p); $assigned[$p.Name] = $true; break }
            }
        }
        $script:CatParts[$cat.Name] = @($list)
        $idx = $clb.Items.Add($cat.Name)
        $clb.SetItemChecked($idx, $true)
    }
    # kategoriye girmeyen kaldiysa Map optimization'a ekle
    foreach ($p in $script:AllParts) {
        if ($assigned.ContainsKey($p.Name)) { continue }
        $script:CatParts['Map optimization'] = @($script:CatParts['Map optimization']) + $p
    }
    $stl.Text = 'Ready.'
})

$ba = New-Object System.Windows.Forms.Button
$ba.Text = 'Select All'; $ba.SetBounds(15, 470, 105, 27)
$ba.Add_Click({ for ($i=0;$i -lt $clb.Items.Count;$i++){ $clb.SetItemChecked($i,$true) } })
$form.Controls.Add($ba)

$bn = New-Object System.Windows.Forms.Button
$bn.Text = 'Select None'; $bn.SetBounds(128, 470, 105, 27)
$bn.Add_Click({ for ($i=0;$i -lt $clb.Items.Count;$i++){ $clb.SetItemChecked($i,$false) } })
$form.Controls.Add($bn)


$pb = New-Object System.Windows.Forms.ProgressBar
$pb.SetBounds(15, 500, 708, 18); $pb.Minimum = 0; $pb.Maximum = 100
$form.Controls.Add($pb)

$stl = New-Object System.Windows.Forms.Label
$stl.SetBounds(15, 521, 708, 18); $stl.Text = 'Ready.'
$form.Controls.Add($stl)

$log = New-Object System.Windows.Forms.TextBox
$log.SetBounds(15, 541, 708, 72); $log.Multiline = $true
$log.ScrollBars = 'Vertical'; $log.ReadOnly = $true
$log.Font = New-Object System.Drawing.Font('Consolas', 8); $form.Controls.Add($log)

$bi = New-Object System.Windows.Forms.Button
$bi.Text = 'INSTALL'; $bi.SetBounds(580, 620, 140, 36)
$bi.Font = New-Object System.Drawing.Font('Segoe UI', 10, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($bi)

$bc = New-Object System.Windows.Forms.Button
$bc.Text = 'Close'; $bc.SetBounds(470, 620, 90, 36)
$bc.Add_Click({ $form.Close() }); $form.Controls.Add($bc)




$b1.Add_Click({
    $f = Find-GameFolder
    if ($f) { $txt.Text = $f; $ld.Text = 'Found automatically.'
              $ld.ForeColor = [System.Drawing.Color]::ForestGreen }
    else { $ld.Text = 'Not found - use "Portable..." to pick your game folder.'
           $ld.ForeColor = [System.Drawing.Color]::Firebrick }
})
$b2.Add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Select the ACE Online folder (must contain ACEonline.atm)'
    if ($dlg.ShowDialog() -eq 'OK') { $txt.Text = $dlg.SelectedPath }
})

$capture = {
    param($block)
    $old = [Console]::Out
    $sw = New-Object System.IO.StringWriter
    [Console]::SetOut($sw)
    try { & $block } finally { [Console]::SetOut($old) }
    $log.AppendText($sw.ToString()); [System.Windows.Forms.Application]::DoEvents()
}

$bi.Add_Click({
    $bi.Enabled = $false
    try {
        $game = $txt.Text.Trim()
        if (-not (Test-GameFolder $game)) {
            $f = Find-GameFolder
            if ($f) { $game = $f; $txt.Text = $f } else {
                [System.Windows.Forms.MessageBox]::Show(
                    "ACE Online not found.`r`nPress `"Portable...`" and select the folder that contains ACEonline.atm.",
                    'ACE Online Optimization Mod','OK','Warning') | Out-Null
                return
            }
        }
        $sel = @()
        for ($i=0;$i -lt $clb.Items.Count;$i++) {
            if ($clb.GetItemChecked($i)) {
                $nm = [string]$clb.Items[$i]
                if ($script:CatParts.ContainsKey($nm)) { $sel += $script:CatParts[$nm] }
            }
        }
        $sel = @($sel | Sort-Object Name)
        if ($sel.Count -eq 0) {
            [System.Windows.Forms.MessageBox]::Show('Select at least one part.',
                'ACE Online Optimization Mod','OK','Warning') | Out-Null; return
        }
        $log.Clear()
        $script:Pb = $pb; $script:Stl = $stl
        $pb.Value = 2; $stl.Text = 'Preparing...'
        [System.Windows.Forms.Application]::DoEvents()
        $sw = New-Object System.IO.StringWriter
        $old = [Console]::Out; [Console]::SetOut($sw)
        try { Do-Install $game $sel } finally { [Console]::SetOut($old) }
        $log.AppendText($sw.ToString())
        $form.TopMost = $true
        [System.Windows.Forms.MessageBox]::Show($form,
            "Installation finished.`r`n`r`nThe game folder was left as it was found (only the game files were modified).",
            'ACE Online Optimization Mod','OK','Information') | Out-Null
        $form.TopMost = $false
    } catch {
        $form.TopMost = $true
        [System.Windows.Forms.MessageBox]::Show($form, "Error: $_",'ACE Online Optimization Mod','OK','Error') | Out-Null
        $form.TopMost = $false
    } finally { $bi.Enabled = $true }
})

[void]$form.ShowDialog()
















