$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$app = 'ClipCove-Windows-x64.exe'
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /codepage:65001 /target:winexe /platform:x64 /optimize+ /win32icon:ClipCove.ico "/out:$app" /r:System.Drawing.dll /r:System.Windows.Forms.dll ClipCove.cs
if ($LASTEXITCODE -ne 0) { throw 'Compilation failed' }
$test = Start-Process -FilePath ".\$app" -ArgumentList '--self-test' -PassThru
if (!$test.WaitForExit(30000)) { $test.Kill(); throw 'Self-test timeout' }
if ($test.ExitCode -ne 0) { if (Test-Path test-error.txt) { Get-Content test-error.txt }; throw "Self-test failed ($($test.ExitCode))" }
$hash = (Get-FileHash $app -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash  $app" | Set-Content SHA256SUMS-Windows.txt -Encoding ascii -NoNewline
Write-Host "Self-test passed. SHA256 $hash"
