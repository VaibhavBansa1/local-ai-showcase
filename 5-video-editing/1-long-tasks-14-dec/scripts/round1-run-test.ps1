param([string]$Only = "both", [switch]$Smoke)
# Runs the same Hermes reel-edit task on Strata, then on llama-server. Logs everything; prints little.
$ErrorActionPreference = "Continue"
$root  = "D:\files\A_Project_folder\local-ai-showcase\reel-edit-test"
$hermes = "C:\Users\vaibh\AppData\Local\hermes\bin\hermes.exe"
$sLog  = "C:\Users\vaibh\AppData\Local\Strata\runtime\app-1.server.log"
$inst  = Get-Content C:\Users\vaibh\.strata\data\native-instances\6d871785-6642-4941-a8e9-036d7b5f17cc.json -Raw | ConvertFrom-Json
$sKey  = $inst.api_key
function Log($m) { "$(Get-Date -Format s)  $m" | Add-Content "$root\progress.log" }

function Run-Hermes($name, $base, $model, $key) {
  $out = "$root\$name"; New-Item -ItemType Directory -Force $out | Out-Null
  (Get-Content "$root\task-template.md" -Raw).Replace("{OUT}", $out) | Set-Content "$out\task.md" -Encoding utf8
  $a = @("chat","--query-file","$out\task.md","--oneshot","--yolo","--max-turns","150","--run-budget","3600",
         "--provider","llamacpp","--base-url",$base,"-m",$model)
  if ($key) { $a += @("--api-key",$key) }
  if ($Smoke) { $a = @("chat","-q","Reply with just: OK","--oneshot","--provider","llamacpp","--base-url",$base,"-m",$model); if ($key) { $a += @("--api-key",$key) } }
  Log "START $name"; $t0 = Get-Date
  & $hermes @a *> "$out\hermes.log"
  $sec = [int]((Get-Date) - $t0).TotalSeconds
  Log "END $name exit=$LASTEXITCODE seconds=$sec final=$(Test-Path "$out\final.mp4")"
  "$sec" | Set-Content "$out\run-seconds.txt"
}

if ($Only -in "both","strata") {
  $n0 = (Get-Content $sLog).Count
  Run-Hermes "strata" "http://127.0.0.1:18500/v1" $inst.model_name $sKey
  Get-Content $sLog | Select -Skip $n0 | Set-Content "$root\strata\engine.log"
}
if ($Smoke -or $Only -eq "strata") { exit }

if ($Only -in "both","llamacpp") {
  Log "stopping Strata to free VRAM"
  Get-Process strata, strata-desktop, strata-vision -ErrorAction SilentlyContinue | Stop-Process -Force
  Get-CimInstance Win32_Process | ? { $_.ExecutablePath -like "*\Strata\*" } | % { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
  Start-Sleep 10
  New-Item -ItemType Directory -Force "$root\llamacpp" | Out-Null
  $ps = "& C:\Users\vaibh\start-qwen4.ps1 *> '$root\llamacpp\engine.log'"
  Start-Process powershell -ArgumentList "-NoProfile","-Command",$ps -WindowStyle Minimized
  for ($i=0; $i -lt 120; $i++) { Start-Sleep 5; try { if ((Invoke-WebRequest http://127.0.0.1:8080/health -UseBasicParsing -TimeoutSec 3).StatusCode -eq 200) { break } } catch {} }
  Log "llama-server ready after $($i*5) s"
  Run-Hermes "llamacpp" "http://127.0.0.1:8080/v1" "qwen4-35b" $null
  Log "ALL DONE (llama-server left running; reopen Strata app when you want it back)"
}
