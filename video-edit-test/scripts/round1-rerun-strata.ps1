# Waits for the llama-server run to finish, swaps back to Strata, re-runs the Strata task cleanly.
$root = "D:\files\A_Project_folder\local-ai-showcase\reel-edit-test"
function Log($m) { "$(Get-Date -Format s)  $m" | Add-Content "$root\progress.log" }
while (-not (Select-String -Path "$root\progress.log" -Pattern 'END llamacpp' -Quiet)) { Start-Sleep 30 }
Log "stopping llama-server, starting Strata app"
Get-Process llama-server -ErrorAction SilentlyContinue | Stop-Process -Force
Start-Sleep 10
if (Test-Path "$root\strata") { Rename-Item "$root\strata" "strata-interrupted-by-sleep" -ErrorAction SilentlyContinue }
Start-Process "C:\Users\vaibh\AppData\Local\Programs\Strata\strata-desktop.exe"
$key = (Get-Content C:\Users\vaibh\.strata\data\native-instances\6d871785-6642-4941-a8e9-036d7b5f17cc.json -Raw | ConvertFrom-Json).api_key
$ok = $false
for ($i=0; $i -lt 120; $i++) {
  Start-Sleep 10
  try { Invoke-RestMethod http://127.0.0.1:18500/v1/models -Headers @{Authorization="Bearer $key"} -TimeoutSec 5 | Out-Null; $ok = $true; break } catch {}
}
if (-not $ok) { Log "Strata engine did not come up in 20 min - open the Strata app and load the model, then run: run-test.ps1 -Only strata"; exit }
Log "Strata engine ready after $($i*10) s"
& powershell -NoProfile -ExecutionPolicy Bypass -File "$root\run-test.ps1" -Only strata
Log "ALL DONE"
