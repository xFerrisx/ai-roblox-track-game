param([string]$PlacePath, [string]$OutPng, [int]$WaitSeconds = 50)
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$exe = Get-ChildItem "$env:LOCALAPPDATA\Roblox\Versions" -Recurse -Filter RobloxStudioBeta.exe -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
if (-not $exe) { Write-Output "NO_STUDIO_EXE"; exit 2 }
Write-Output ("STUDIO_EXE=" + $exe)
Start-Process -FilePath $exe -ArgumentList ('"' + $PlacePath + '"')
Start-Sleep -Seconds $WaitSeconds
$p = Get-Process RobloxStudioBeta -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowTitle -like '*TurboArcadePreview*' } | Sort-Object StartTime -Descending | Select-Object -First 1
if ($p) { Write-Output ("PID=" + $p.Id + " HWND=" + $p.MainWindowHandle.ToInt64()) } else { Write-Output "NO_WINDOW" }
$bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$bmp = New-Object System.Drawing.Bitmap $bounds.Width, $bounds.Height
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($bounds.Location, [System.Drawing.Point]::Empty, $bounds.Size)
$bmp.Save($OutPng, [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()
Get-Process RobloxStudioBeta -ErrorAction SilentlyContinue | Select-Object Id, MainWindowTitle | Format-Table -AutoSize
Write-Output ("SHOT=" + $OutPng)
