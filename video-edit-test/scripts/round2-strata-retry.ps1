# Strata retry: identical to run A (same task, same 150-turn cap, same engine settings).
$R = "D:\files\A_Project_folder\local-ai-showcase\reel-edit-test\round2"; $name = "A2-strata-retry"; $out = "$R\$name"
$hermes = "C:\Users\vaibh\AppData\Local\hermes\bin\hermes.exe"
$inst = Get-Content C:\Users\vaibh\.strata\data\native-instances\6d871785-6642-4941-a8e9-036d7b5f17cc.json -Raw | ConvertFrom-Json
$py = "C:\Users\vaibh\AppData\Local\Strata\components\control\0.1.78\python\python.exe"
function Log($m) { "$(Get-Date -Format s)  $m" | Add-Content "$R\progress.log" }
function StrataUp { try { Invoke-RestMethod http://127.0.0.1:18500/v1/models -Headers @{Authorization="Bearer $($inst.api_key)"} -TimeoutSec 5 | Out-Null; $true } catch { $false } }
Get-Process llama-server -ErrorAction SilentlyContinue | Stop-Process -Force
if (-not (StrataUp)) {
  Start-Process $py -ArgumentList "-m","serve.server","--engine","strata","--config","C:\Users\vaibh\.strata\data\native-instances\6d871785-6642-4941-a8e9-036d7b5f17cc.json","--host","127.0.0.1","--port","18500" -WorkingDirectory "C:\Users\vaibh\AppData\Local\Strata\components\control\0.1.78" -WindowStyle Hidden
  for ($i=0; $i -lt 60 -and -not (StrataUp); $i++) { Start-Sleep 10 } }
Log "Strata up: $(StrataUp)"
New-Item -ItemType Directory -Force $out | Out-Null
(Get-Content "$R\task-template.md" -Raw).Replace("{OUT}", $out) | Set-Content "$out\task.md" -Encoding utf8
$a = @("chat","--query-file","$out\task.md","--oneshot","--yolo","--max-turns","150","--run-budget","3600","--provider","llamacpp","--base-url","http://127.0.0.1:18500/v1","-m",$inst.model_name,"--api-key",$inst.api_key)
Log "START $name"; $t0 = Get-Date
& $hermes @a *> "$out\hermes.log"
Log "END $name minutes=$([math]::Round(((Get-Date)-$t0).TotalMinutes,1)) final=$(Test-Path "$out\final.mp4")"
