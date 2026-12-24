# Backup sampler: llama-server /metrics every 60 s until round 2 ends.
$R = "D:\files\A_Project_folder\local-ai-showcase\reel-edit-test\round2"
$f = "$R\llama-metrics-samples.csv"
if (-not (Test-Path $f)) { "time,model_pid,pred_tokens,pred_seconds,prompt_tokens,prompt_seconds,vram_mib" | Set-Content $f }
while (-not (Select-String -Path "$R\progress.log" -Pattern 'ALL DONE' -Quiet)) {
  try {
    $m = (Invoke-WebRequest http://127.0.0.1:8080/metrics -UseBasicParsing -TimeoutSec 5).Content
    $v = @{}; foreach ($l in ($m -split "`n")) { if ($l -match '^llamacpp:(\w+)\s+([\d.eE+-]+)') { $v[$matches[1]] = $matches[2] } }
    $procId = (Get-Process llama-server -ErrorAction SilentlyContinue | Select -First 1).Id
    $vr = (nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits).Trim()
    "$(Get-Date -Format s),$procId,$($v.tokens_predicted_total),$($v.tokens_predicted_seconds_total),$($v.prompt_tokens_total),$($v.prompt_seconds_total),$vr" | Add-Content $f
  } catch {}
  Start-Sleep 60
}
