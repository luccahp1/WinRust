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
if ($script:bad) { exit 1 }
