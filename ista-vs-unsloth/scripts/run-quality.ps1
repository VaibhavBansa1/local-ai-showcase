# Unsloth vs ISTA quality test: 4 round-2 prompts x 2 runs each, same llama.cpp flags. Outputs are saved blind (X/Y).
$Q = "D:\files\A_Project_folder\local-ai-showcase\quality-test"; $P = "D:\files\A_Project_folder\local-ai-showcase\prompts"
$py = "$env:USERPROFILE\.platformio\penv\Scripts\python.exe"; $ls = "C:\Users\vaibh\Tools\llama.cpp-b12977\llama-server.exe"
$U = "C:\Users\vaibh\.cache\huggingface\hub\models--unsloth--Qwen4-35B-A3B-GGUF\snapshots\85a51187d937d87d799be9a10fa30732ee31432c\UD-IQ3_XXS"
$ISTA = "D:\files\A_Project_folder\models\ista-qwen4-35b-a3b\Qwen4-35B-A3B-GSQ-RCO-IQ3_XXS-00001-of-00002.gguf"
$common = @("-ngl","99","-cmoe","--moe-cache-mib","8000","--fit","off","-fa","on","-c","131072","--cache-type-k","q8_0","--cache-type-v","q8_0",
  "--jinja","-np","2","--kv-unified","--alias","qwen4-35b","--port","8080","--load-mode","mmap","--lazy-mode","on","-ot","per_layer_token_embd=CPU",
  "--temp","1.0","--top-p","0.95","--top-k","20","--min-p","0.0")
function Log($m) { "$(Get-Date -Format s)  $m" | Add-Content "$Q\progress.log" }
$xIsUnsloth = (Get-Random -Maximum 2) -eq 0
"X = $(if($xIsUnsloth){'Unsloth'}else{'ISTA'}); Y = $(if($xIsUnsloth){'ISTA'}else{'Unsloth'})" | Set-Content "$Q\KEY-do-not-open.txt"
$models = @(@{name="Unsloth"; args=@("-m","$U\Qwen4-35B-A3B-UD-IQ3_XXS-00001-of-00002.gguf")},
            @{name="ISTA"; args=@("-m",$ISTA,"--ple","$U\Qwen4-35B-A3B-UD-IQ3_XXS-00002-of-00002.gguf")})
New-Item -ItemType Directory -Force "$Q\blind" | Out-Null
foreach ($md in $models) {
  $label = if (($md.name -eq "Unsloth") -eq $xIsUnsloth) { "X" } else { "Y" }
  Get-Process llama-server -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep 5
  Start-Process $ls -ArgumentList ($md.args + $common) -RedirectStandardError "$Q\server-$label.log" -WindowStyle Hidden | Out-Null
  $ok = $false; for ($i=0; $i -lt 90; $i++) { Start-Sleep 5; try { if ((Invoke-WebRequest http://127.0.0.1:8080/health -UseBasicParsing -TimeoutSec 3).StatusCode -eq 200) { $ok=$true; break } } catch {} }
  Log "model $label up=$ok"; if (-not $ok) { continue }
  foreach ($run in 1,2) { foreach ($f in Get-ChildItem $P -Filter *.txt | Sort Name) {
    $o = "$Q\blind\$($f.BaseName)-$label-run$run.md"
    & $py $Q\ask.py $f.FullName $o $label *>> "$Q\progress.log"
  } }
}
Get-Process llama-server -ErrorAction SilentlyContinue | Stop-Process -Force
Log "ALL DONE"
