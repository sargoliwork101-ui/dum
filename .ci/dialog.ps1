# Temporary: waits for the real question box of the window, records where it is,
# takes a picture of the box and of the screen, and answers Yes.
param($Title, $Png, $Report)
try {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    Add-Type -Name Dlg -Namespace CiWin -MemberDefinition @'
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr h, uint cmd);
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, System.Text.StringBuilder s, int max);
[StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
[DllImport("user32.dll")] public static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
'@
    $api = [CiWin.Dlg]
    function Say($s) { Add-Content $Report $s -Encoding UTF8 }
    function Name-Of($h) { $t = New-Object System.Text.StringBuilder 200; [void]$api::GetWindowText($h, $t, 200); return ('' + $h + ' "' + $t + '"') }
    function Save-Screen([string]$file) {
        $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $bmp = New-Object System.Drawing.Bitmap($b.Width, $b.Height)
        $g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen(0, 0, 0, 0, $b.Size); $g.Dispose()
        $bmp.Save($file, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    }
    $h = [IntPtr]::Zero
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($h -eq [IntPtr]::Zero -and $sw.Elapsed.TotalSeconds -lt 60) { Start-Sleep -Milliseconds 300; $h = $api::FindWindow('#32770', $Title) }
    if ($h -eq [IntPtr]::Zero) { Say 'FAIL the question box never appeared'; return }
    Start-Sleep -Seconds 2
    $r = New-Object 'CiWin.Dlg+RECT'
    [void]$api::GetWindowRect($h, [ref]$r)
    Say ('  the box as it opened: visible={0} at {1},{2} - {3},{4} owner={5} foreground={6}' -f $api::IsWindowVisible($h), $r.Left, $r.Top, $r.Right, $r.Bottom, (Name-Of $api::GetWindow($h, 4)), (Name-Of $api::GetForegroundWindow()))
    Save-Screen $Png
    $w = $r.Right - $r.Left; $hh = $r.Bottom - $r.Top
    if ($w -gt 0 -and $hh -gt 0) {
        $bmp = New-Object System.Drawing.Bitmap($w, $hh)
        $g = [System.Drawing.Graphics]::FromImage($bmp); $dc = $g.GetHdc(); [void]$api::PrintWindow($h, $dc, 2); $g.ReleaseHdc($dc); $g.Dispose()
        $bmp.Save(($Png -replace '\.png$', '-box.png'), [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    }
    [void]$api::SetWindowPos($h, [IntPtr](-1), 0, 0, 0, 0, 0x43)
    Start-Sleep -Seconds 2
    Save-Screen ($Png -replace '\.png$', '-front.png')
    [void]$api::PostMessage($h, 0x0111, [IntPtr]6, [IntPtr]::Zero)   # WM_COMMAND, IDYES
} catch { Add-Content $Report ('FAIL dialog helper: ' + $_) -Encoding UTF8 }
