param([string]$PlacePath, [int]$WaitSeconds = 40)
$exe = Get-ChildItem "$env:LOCALAPPDATA\Roblox\Versions" -Recurse -Filter RobloxStudioBeta.exe -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
if (-not $exe) { Write-Output "NO_STUDIO_EXE"; exit 2 }
$p = Start-Process -FilePath $exe -ArgumentList ('"' + $PlacePath + '"') -PassThru
Write-Output ("STARTED=" + $p.Id)
if ($WaitSeconds -gt 0) {
  for ($i = 0; $i -lt $WaitSeconds; $i++) {
    Start-Sleep -Seconds 1
    $q = Get-Process -Id $p.Id -ErrorAction SilentlyContinue
    if (-not $q) { Write-Output ("EXITED after " + $i + "s"); exit 3 }
    if ($q.MainWindowTitle -like "*test_v8*") { Write-Output ("READY pid=" + $q.Id + " hwnd=" + $q.MainWindowHandle.ToInt64() + " t=" + $i + "s"); exit 0 }
  }
  $q = Get-Process -Id $p.Id -ErrorAction SilentlyContinue
  if ($q) { Write-Output ("TIMEOUT pid=" + $q.Id + " title=" + $q.MainWindowTitle) } else { Write-Output "EXITED" }
}
