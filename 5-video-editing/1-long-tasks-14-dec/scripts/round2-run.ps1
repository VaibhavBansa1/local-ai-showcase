# Round 2: same comedy-reel task on 3 setups. Measures speed/VRAM every 60 s, aborts a run if
# generation < 40 tok/s (3-min window, minutes 3-15). Writes results.csv + metrics-<cfg>.csv.
$R = "D:\files\A_Project_folder\local-ai-showcase\reel-edit-test\round2"
$hermes = "C:\Users\vaibh\AppData\Local\hermes\bin\hermes.exe"
$ls = "C:\Users\vaibh\Tools\llama.cpp-b12977\llama-server.exe"
$U = "C:\Users\vaibh\.cache\huggingface\hub\models--unsloth--Qwen4-35B-A3B-GGUF\snapshots\85a51187d937d87d799be9a10fa30732ee31432c\UD-IQ3_XXS"
$ISTA = "D:\files\A_Project_folder\models\ista-qwen4-35b-a3b\Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf"
$inst = Get-Content C:\Users\vaibh\.strata\data\native-instances\6d871785-6642-4941-a8e9-036d7b5f17cc.json -Raw | ConvertFrom-Json
$sLog = "C:\Users\vaibh\AppData\Local\Strata\runtime\app-1.server.log"
function Log($m) { "$(Get-Date -Format s)  $m" | Add-Content "$R\progress.log" }
$common = @("-ngl","99","-cmoe","--moe-cache-mib","8000","--fit","off","-fa","on","-c","131072","--cache-type-k","q8_0","--cache-type-v","q8_0",
  "--jinja","-np","2","--kv-unified","--alias","qwen4-35b","--port","8080","--load-mode","mmap","--lazy-mode","on","-ot","per_layer_token_embd=CPU",
  "--temp","1.0","--top-p","0.95","--top-k","20","--min-p","0.0","--metrics","--mmproj","$U\mmproj-BF16.gguf")

function GenCounters($kind) {  # cumulative generated tokens and seconds
  if ($kind -eq "strata") {
    $t=0.0; $s=0.0
    Select-String -Path $sLog -Pattern 'done: (\d+) tokens in ([\d.]+) s' | Select -Skip $script:s0 | % { $t+=[double]$_.Matches[0].Groups[1].Value; $s+=[double]$_.Matches[0].Groups[2].Value }
    return @($t,$s,0,0)
  }
  try { $m = (Invoke-WebRequest http://127.0.0.1:8080/metrics -UseBasicParsing -TimeoutSec 5).Content } catch { return @(0,0,0,0) }
  $g = { param($n) $x = [regex]::Match($m, "(?m)^llamacpp:$n\s+([\d.e+]+)"); if ($x.Success) { [double]$x.Groups[1].Value } else { 0 } }
  return @((& $g 'tokens_predicted_total'), (& $g 'tokens_predicted_seconds_total'), (& $g 'prompt_tokens_total'), (& $g 'prompt_seconds_total'))
}
function GpuNow { $v = [int](nvidia-smi --query-gpu=memory.used --format=csv,noheader,nounits)
  $sh = 0; try { $sh = [math]::Round(((Get-Counter '\GPU Adapter Memory(*)\Shared Usage' -ErrorAction Stop).CounterSamples | Measure CookedValue -Max).Maximum/1MB) } catch {}
  return @($v,$sh) }

function Run-Cfg($name, $kind, $base, $model, $key) {
  $out = "$R\$name"; New-Item -ItemType Directory -Force $out | Out-Null
  (Get-Content "$R\task-template.md" -Raw).Replace("{OUT}", $out) | Set-Content "$out\task.md" -Encoding utf8
  $a = @("chat","--query-file","$out\task.md","--oneshot","--yolo","--max-turns","150","--run-budget","3600","--provider","llamacpp","--base-url",$base,"-m",$model)
  if ($key) { $a += @("--api-key",$key) }
  if ($kind -eq "strata") { $script:s0 = (Select-String -Path $sLog -Pattern 'done: (\d+) tokens').Count }
  $c0 = GenCounters $kind; $t0 = Get-Date; $hist = @(); $aborted = $false; $vmax=0; $shmax=0
  "min,vram_mib,shared_mib,gen_tokens,gen_seconds,window_tok_s" | Set-Content "$R\metrics-$name.csv"
  Log "START $name"
  $p = Start-Process $hermes -ArgumentList $a -RedirectStandardOutput "$out\hermes.log" -RedirectStandardError "$out\hermes.err" -PassThru -WindowStyle Hidden
  $min = 0
  while (-not $p.HasExited) {
    Start-Sleep 60; $min++
    $c = GenCounters $kind; $g = GpuNow; $vmax=[math]::Max($vmax,$g[0]); $shmax=[math]::Max($shmax,$g[1])
    $hist += ,@($c[0]-$c0[0], $c[1]-$c0[1])
    $w = ""; if ($hist.Count -ge 4) { $dt=$hist[-1][0]-$hist[-4][0]; $ds=$hist[-1][1]-$hist[-4][1]; if ($ds -gt 0) { $w=[math]::Round($dt/$ds,1) } }
    "$min,$($g[0]),$($g[1]),$($hist[-1][0]),$([math]::Round($hist[-1][1],1)),$w" | Add-Content "$R\metrics-$name.csv"
    if ($min -ge 3 -and $min -le 15 -and $w -ne "" -and $dt -ge 300 -and [double]$w -lt 40) {
      Log "ABORT ${name}: window speed $w tok/s < 40"; Stop-Process -Id $p.Id -Force; $aborted = $true; break }
  }
  $sec = [int]((Get-Date)-$t0).TotalSeconds; $c = GenCounters $kind
  $gt=$c[0]-$c0[0]; $gs=$c[1]-$c0[1]; $pt=$c[2]-$c0[2]; $ps=$c[3]-$c0[3]
  $fin = Test-Path "$out\final.mp4"; $fd = ""; if ($fin) { $fd = (ffprobe -v error -show_entries format=duration:stream=width,height -of csv=p=0 "$out\final.mp4") -join ' ' }
  $msgs = (Select-String -Path "$out\hermes.log" -Pattern '^Messages:\s*(.*)' | Select -Last 1).Matches.Groups[1].Value
  $row = [pscustomobject]@{config=$name; minutes=[math]::Round($sec/60,1); aborted=$aborted; final=$fin; final_info=$fd; messages=$msgs
    gen_tokens=[int]$gt; gen_tok_s=$(if($gs){[math]::Round($gt/$gs,1)}else{""}); prompt_tok_s=$(if($ps){[math]::Round($pt/$ps,1)}else{"n/a"}); vram_peak_mib=$vmax; shared_peak_mib=$shmax}
  $row | Export-Csv "$R\results.csv" -Append -NoTypeInformation
  Log "END $name minutes=$($row.minutes) final=$fin gen_tok_s=$($row.gen_tok_s) aborted=$aborted"
}
function Start-Llama($m, $extra) {
  Get-Process llama-server -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep 5
  $args2 = @("-m",$m) + $extra + $common
  Start-Process $ls -ArgumentList $args2 -RedirectStandardError "$R\llama-$(Split-Path $m -Leaf).log" -WindowStyle Hidden | Out-Null
  for ($i=0; $i -lt 90; $i++) { Start-Sleep 5; try { if ((Invoke-WebRequest http://127.0.0.1:8080/health -UseBasicParsing -TimeoutSec 3).StatusCode -eq 200) { return $true } } catch {} }
  return $false
}
function Stop-Strata { Get-CimInstance Win32_Process | ? { $_.ExecutablePath -like "*\Strata\*" } | % { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }; Start-Sleep 10 }

# 1) Strata + Unsloth (start engine if down)
$py="C:\Users\vaibh\AppData\Local\Strata\components\control\0.1.78\python\python.exe"
function StrataUp { try { Invoke-RestMethod http://127.0.0.1:18500/v1/models -Headers @{Authorization="Bearer $($inst.api_key)"} -TimeoutSec 5 | Out-Null; $true } catch { $false } }
if (-not (StrataUp)) { Get-Process llama-server -ErrorAction SilentlyContinue | Stop-Process -Force
  Start-Process $py -ArgumentList "-m","serve.server","--engine","strata","--config","C:\Users\vaibh\.strata\data\native-instances\6d871785-6642-4941-a8e9-036d7b5f17cc.json","--host","127.0.0.1","--port","18500" -WorkingDirectory "C:\Users\vaibh\AppData\Local\Strata\components\control\0.1.78" -WindowStyle Hidden
  for ($i=0; $i -lt 60 -and -not (StrataUp); $i++) { Start-Sleep 10 }; Log "Strata engine up: $(StrataUp)" }
Run-Cfg "A-strata-unsloth" "strata" "http://127.0.0.1:18500/v1" $inst.model_name $inst.api_key
Stop-Strata
# 2) llama.cpp + Unsloth (vision on, MoE cache 8000)
if (Start-Llama "$U\Qwen4-35B-A3B-UD-IQ3_XXS-00001-of-00002.gguf" @()) { Run-Cfg "B-llama-unsloth" "llama" "http://127.0.0.1:8080/v1" "qwen4-35b" $null } else { Log "B: llama-server failed to start" }
# 3) llama.cpp + ISTA main file + Unsloth lookup table
if (Start-Llama $ISTA @("--ple","$U\Qwen4-35B-A3B-UD-IQ3_XXS-00002-of-00002.gguf")) { Run-Cfg "C-llama-ista" "llama" "http://127.0.0.1:8080/v1" "qwen4-35b" $null } else { Log "C: llama-server failed to start" }
Get-Process llama-server -ErrorAction SilentlyContinue | Stop-Process -Force
Log "ALL DONE"

