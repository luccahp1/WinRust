$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class U {
 public struct R { public int L, T, Rt, B; }
 [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindowW(string c, [MarshalAs(UnmanagedType.LPWStr)] string t);
 [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out R r);
 [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
 [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
 [DllImport("user32.dll")] public static extern void mouse_event(uint f, int x, int y, uint d, UIntPtr e);
 [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
 [DllImport("user32.dll")] public static extern int GetSystemMetrics(int i);
}
'@
[void][U]::SetProcessDPIAware()
New-Item -ItemType Directory -Force shots | Out-Null
Set-Content C:\fake-output.txt 0 -NoNewline
Set-Content "$env:APPDATA\topbar-island.txt" 1 -NoNewline
Set-Content "$env:APPDATA\topbar-island-rest.txt" 2 -NoNewline
$p = Start-Process target\release\topbar.exe -PassThru
$sw = [U]::GetSystemMetrics(0)
[void][U]::SetCursorPos(100, 500)
Start-Sleep 8
if ($p.HasExited) { throw "topbar exited: $($p.ExitCode)" }
$h = [U]::FindWindowW('topbar_island', [NullString]::Value)
if ($h -eq [IntPtr]::Zero) { throw 'no island window' }
function Rect { $r = New-Object U+R; [void][U]::GetWindowRect($h, [ref]$r); $r }
$script:n = 0; $script:bad = 0
function Look($name) {
    $script:n++; $r = Rect
    Write-Host ("{0} {1}: {2},{3} {4}x{5} current={6}" -f $script:n, $name, $r.L, $r.T, ($r.Rt - $r.L), ($r.B - $r.T), (Get-Content C:\fake-output.txt))
    $b = New-Object Drawing.Bitmap 420, 300; $g = [Drawing.Graphics]::FromImage($b)
    $g.CopyFromScreen([int]($sw / 2 - 210), 0, 0, 0, $b.Size); $b.Save("$PWD\shots\$($script:n)-$name.png"); $r
}
function Check($what, $ok) { Write-Host ($(if ($ok) { 'ok   ' } else { $script:bad++; 'FAIL ' }) + $what) }
function Glide($x, $y) { # in steps, like a hand
    $from = [Windows.Forms.Cursor]::Position
    1..12 | ForEach-Object { [void][U]::SetCursorPos($from.X + ($x - $from.X) * $_ / 12, $from.Y + ($y - $from.Y) * $_ / 12); Start-Sleep -Milliseconds 15 }
}
Add-Type -AssemblyName System.Windows.Forms
function Click { [U]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 40; [U]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero) }

$rest = Look 'rest'
Glide ($sw / 2) 1; Start-Sleep -Milliseconds 1200
$open = Look 'open'; $oh = $open.B - $open.T
Check 'the island opens, no list yet' ($oh -gt 70 -and $oh -lt 120)
$right = $open.Rt; $cy = $open.T + $(if ($oh -gt 95) { $oh - 22 } else { 25 })
Glide ($right - 91) $cy; Start-Sleep -Milliseconds 900
$list = Look 'hover'
Check 'the list unfolds on hover: 4 rows' (($list.B - $list.T) - $oh -eq 4 * 28 + 8)
Check 'hovering alone switches nothing' ((Get-Content C:\fake-output.txt) -eq '0')
# down and across the screenshot button to the third row
Glide ($right - 59) ($open.T + $oh - 4); Glide ($right - 90) ($open.B + 2 * 28 + 14); Start-Sleep -Milliseconds 500
$row = Look 'row'
Check 'the list stays on the way to a row' (($row.B - $row.T) -eq ($list.B - $list.T))
Click; Start-Sleep -Milliseconds 600
[void](Look 'picked')
Check 'a click picks that output' ((Get-Content C:\fake-output.txt) -eq '2')
Glide ($right - 90) ($open.B + 14); Start-Sleep -Milliseconds 300; Click; Start-Sleep -Milliseconds 500
[void](Look 'picked-first')
Check 'and another one, without opening it again' ((Get-Content C:\fake-output.txt) -eq '0')
Glide 100 600; Start-Sleep -Milliseconds 1500
$end = Look 'closed'
Check 'it folds away when the pointer leaves' (($end.B - $end.T) -eq ($rest.B - $rest.T))
Glide ($sw / 2) 1; Start-Sleep -Milliseconds 1200
$again = Look 'open-again'
Check 'it opens without the list next time' (($again.B - $again.T) -eq $oh)
Check 'the bar is still running' (-not $p.HasExited)
Stop-Process $p -Force

# ---- the dock that hides into a pill
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class W {
 public struct P { public int X, Y; }
 [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(P p);
}
'@
New-Item -ItemType Directory -Force C:\ProgramData\WinRust | Out-Null
Set-Content C:\ProgramData\WinRust\style.txt dock -NoNewline
Set-Content C:\ProgramData\WinRust\autohide.txt 1 -NoNewline
foreach ($o in @{ 'hide-pill' = 2; 'hide-delay' = 500; 'fit-content' = 1; 'no-gear' = 1; 'no-power' = 1; 'no-taskview' = 1; 'island-rest' = 0 }.GetEnumerator()) {
    Set-Content "$env:APPDATA\topbar-$($o.Key).txt" $o.Value -NoNewline
}
Start-Process notepad; Start-Process mspaint -ErrorAction SilentlyContinue; Start-Sleep 3
[void][U]::SetCursorPos(200, 200)
$p = Start-Process target\release\topbar.exe -PassThru
Start-Sleep 9
$sh = [U]::GetSystemMetrics(1)
function Wnd($class) {
    $w = [U]::FindWindowW($class, [NullString]::Value)
    if ($w -eq [IntPtr]::Zero -or -not [U]::IsWindowVisible($w)) { return $null }
    $r = New-Object U+R; [void][U]::GetWindowRect($w, [ref]$r); $r
}
function Low($name) {
    $script:n++; $bar = Wnd 'topbar'; $pill = Wnd 'topbar_shelf'
    $t = { param($r) if ($r) { "$($r.L),$($r.T) $($r.Rt - $r.L)x$($r.B - $r.T)" } else { 'none' } }
    Write-Host "$($script:n) $name`: bar=$(& $t $bar) pill=$(& $t $pill) screen=${sw}x$sh"
    $b = New-Object Drawing.Bitmap 800, 120; $g = [Drawing.Graphics]::FromImage($b)
    $g.CopyFromScreen([int]($sw / 2 - 400), $sh - 120, 0, 0, $b.Size); $b.Save("$PWD\shots\$($script:n)-$name.png")
    @{ bar = $bar; pill = $pill }
}
$a = Low 'pill-rest'
Check 'the dock is away and the pill is there' (-not $a.bar -and $a.pill)
if ($a.pill) {
    Check 'the pill is a sliver in the middle of the bottom edge' (($a.pill.Rt - $a.pill.L) -le 90 -and ($a.pill.Rt - $a.pill.L) -ge 40 -and ($a.pill.B - $a.pill.T) -le 22 -and $a.pill.B -eq $sh -and [Math]::Abs($a.pill.L + $a.pill.Rt - $sw) -le 2)
    $pt = New-Object W+P; $pt.X = $sw / 2; $pt.Y = $sh - 15
    Check 'a click on it would reach the app below' ([W]::WindowFromPoint($pt) -ne [U]::FindWindowW('topbar_shelf', [NullString]::Value))
}
Glide ($sw / 2) ($sh - 60); Start-Sleep -Milliseconds 800
$c = Low 'near'
Check 'passing above it does not call the dock' (-not $c.bar)
Glide ($sw / 2) ($sh - 15); Start-Sleep -Milliseconds 1200
$c = Low 'pointed-at'
Check 'pointing at the pill brings the dock, and the pill goes' ($c.bar -and -not $c.pill -and $c.bar.B -le $sh)
Glide ($sw / 2 + 40) ($sh - 30); Start-Sleep -Milliseconds 1500
$c = Low 'on-the-dock'
Check 'the dock stays under the pointer' ([bool]$c.bar)
Glide 300 300; Start-Sleep -Milliseconds 2000
$c = Low 'left'
Check 'the dock leaves and the pill is back' (-not $c.bar -and $c.pill)
1..5 | ForEach-Object { Glide ($sw / 2) ($sh - 12); Start-Sleep -Milliseconds 250; Glide 300 300; Start-Sleep -Milliseconds 250 }
Start-Sleep 2
$c = Low 'after-fidgeting'
Check 'quick in and out leaves the pill, not both or none' (-not $c.bar -and $c.pill)
# the other choice, live: the wide pill with the apps
Add-Type 'using System;using System.Runtime.InteropServices;public static class M{[DllImport("user32.dll",CharSet=CharSet.Unicode)]public static extern uint RegisterWindowMessageW(string s);[DllImport("user32.dll")]public static extern bool PostMessageW(IntPtr h,uint m,IntPtr w,IntPtr l);}'
Set-Content "$env:APPDATA\topbar-hide-pill.txt" 1 -NoNewline
[void][M]::PostMessageW([U]::FindWindowW('topbar', [NullString]::Value), [M]::RegisterWindowMessageW('WinRustReloadBarOpts'), [IntPtr]::Zero, [IntPtr]::Zero)
Start-Sleep 3; $c = Low 'wide-pill'
Check 'the wide pill comes with its setting' ($c.pill -and ($c.pill.Rt - $c.pill.L) -ge 320)
function Trail($what) { # the island's size and the pointer while it settles
    $t = 1..10 | ForEach-Object { Start-Sleep -Milliseconds 250; $q = Rect; $c = [Windows.Forms.Cursor]::Position; "$($q.Rt - $q.L)x$($q.B - $q.T)@$($c.X),$($c.Y)" }
    Write-Host "trail $what`: $($t -join ' ')"
}
# ---- the island as a line
$h = [U]::FindWindowW('topbar_island', [NullString]::Value)
$l = Look 'line'
Check 'the island is a line at rest' (($l.B - $l.T) -le 6 -and ($l.Rt - $l.L) -le 40)
Glide ($sw / 2 + 20) 40; Start-Sleep -Milliseconds 700; $l = Look 'below-the-line'
Check 'below the line nothing opens' (($l.B - $l.T) -le 6)
foreach ($at in @(0, 7), @(-40, 7), @(0, 0)) {
    Glide ($sw / 2 + $at[0]) $at[1]; Start-Sleep -Milliseconds 1000; $l = Look "line-$($at -join '-')"
    Check "the pointer at $($at -join ', ') opens it" (($l.B - $l.T) -gt 70)
    Glide 300 400; Trail 'left'; $l = Look 'after'
    Check 'and it is a line again after' (($l.B - $l.T) -le 6)
}
Glide 300 5; Glide ($sw - 300) 5; Trail 'swept'; $l = Look 'swept'
Check 'sweeping past it opens nothing' (($l.B - $l.T) -le 6)
Check 'the bar is still running' (-not $p.HasExited)
Stop-Process $p -Force
if ($script:bad) { exit 1 }
