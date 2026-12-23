# Temporary: waits for the real question box of the window, takes a picture of the
# screen and answers Yes.
param($Title, $Png, $Report)
try {
    Add-Type -AssemblyName System.Windows.Forms, System.Drawing
    $api = Add-Type -Name Dlg -Namespace CiWin -PassThru -MemberDefinition @'
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
[DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
'@
    $h = [IntPtr]::Zero
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($h -eq [IntPtr]::Zero -and $sw.Elapsed.TotalSeconds -lt 60) { Start-Sleep -Milliseconds 300; $h = $api::FindWindow('#32770', $Title) }
    if ($h -eq [IntPtr]::Zero) { Add-Content $Report 'FAIL the question box never appeared' -Encoding UTF8; return }
    [void]$api::SetWindowPos($h, [IntPtr](-1), 0, 0, 0, 0, 3)
    Start-Sleep -Seconds 2
    $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bmp = New-Object System.Drawing.Bitmap($b.Width, $b.Height)
    $g = [System.Drawing.Graphics]::FromImage($bmp); $g.CopyFromScreen(0, 0, 0, 0, $b.Size); $g.Dispose()
    $bmp.Save($Png, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
    [void]$api::PostMessage($h, 0x0111, [IntPtr]6, [IntPtr]::Zero)   # WM_COMMAND, IDYES
} catch { Add-Content $Report ('FAIL dialog helper: ' + $_) -Encoding UTF8 }
