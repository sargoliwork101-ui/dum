# Temporary: waits for the real question box of the window, records which windows
# are on top of what, takes pictures of the screen and answers Yes.
param($Title, $Png, $Report)
try {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    Add-Type -Name Dlg -Namespace CiWin -MemberDefinition @'
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern IntPtr GetTopWindow(IntPtr h);
[DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr h, uint cmd);
[DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int index);
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int max);
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h, System.Text.StringBuilder s, int max);
[DllImport("dwmapi.dll")] public static extern int DwmGetWindowAttribute(IntPtr h, int attr, out int value, int size);
[StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
'@
    $api = [CiWin.Dlg]
    function Say($s) { Add-Content $Report $s -Encoding UTF8 }
    function Save-Screen([string]$file) {
        $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $bmp = New-Object System.Drawing.Bitmap($b.Width, $b.Height)
        $g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen(0, 0, 0, 0, $b.Size); $g.Dispose()
        $bmp.Save($file, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    }
    function Dump-Windows([string]$when, $box) {
        Say ('  windows from the top, ' + $when + ' (box=' + $box + ' foreground=' + $api::GetForegroundWindow() + '):')
        $w = $api::GetTopWindow([IntPtr]::Zero); $n = 0
        while ($w -ne [IntPtr]::Zero -and $n -lt 14) {
            if ($api::IsWindowVisible($w)) {
                $t = New-Object System.Text.StringBuilder 200; [void]$api::GetWindowText($w, $t, 200)
                $c = New-Object System.Text.StringBuilder 200; [void]$api::GetClassName($w, $c, 200)
                $r = New-Object 'CiWin.Dlg+RECT'; [void]$api::GetWindowRect($w, [ref]$r)
                $cloak = 0; [void]$api::DwmGetWindowAttribute($w, 14, [ref]$cloak, 4)
                $ex = $api::GetWindowLong($w, -20)
                if (($r.Right - $r.Left) -gt 2 -and ($r.Bottom - $r.Top) -gt 2) {
                    Say ('    {0} [{1}] "{2}" {3},{4}-{5},{6} ex=0x{7:X8} cloaked={8} owner={9}' -f $w, $c, $t, $r.Left, $r.Top, $r.Right, $r.Bottom, $ex, $cloak, $api::GetWindow($w, 4))
                    $n++
                }
            }
            $w = $api::GetWindow($w, 2)
        }
    }
    $h = [IntPtr]::Zero
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($h -eq [IntPtr]::Zero -and $sw.Elapsed.TotalSeconds -lt 60) { Start-Sleep -Milliseconds 300; $h = $api::FindWindow('#32770', $Title) }
    if ($h -eq [IntPtr]::Zero) { Say 'FAIL the question box never appeared'; return }
    Start-Sleep -Seconds 3
    Dump-Windows 'box open' $h
    Save-Screen $Png
    [void]$api::PostMessage($h, 0x0111, [IntPtr]6, [IntPtr]::Zero)   # WM_COMMAND, IDYES
} catch { Add-Content $Report ('FAIL dialog helper: ' + $_) -Encoding UTF8 }
