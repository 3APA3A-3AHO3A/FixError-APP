# Проверка сборки Windows на раннере CI (там есть права администратора):
# тихая установка, запуск приложения, один экземпляр, TUN ядра и уборка
# за ним, тихое удаление. Запуск: pwsh tool/ci/windows-smoke.ps1 build\installer\FixError-Setup.exe
param([Parameter(Mandatory)][string]$Setup)
$ErrorActionPreference = 'Stop'
function Step($t) { Write-Host "::group::$t" }
function Done { Write-Host '::endgroup::' }

Step 'Тихая установка'
$p = Start-Process $Setup -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART' -Wait -PassThru
if ($p.ExitCode -ne 0) { throw "установщик: код $($p.ExitCode)" }
$app = Join-Path $env:ProgramFiles 'FixError'
foreach ($f in 'fixerror.exe', 'prizrak.exe', 'flutter_windows.dll', 'data\app.so', 'data\flutter_assets\assets\certs\cacert.pem') {
  if (-not (Test-Path (Join-Path $app $f))) { throw "нет $f" }
}
# Библиотеки Visual C++ должны лежать рядом: на чистой Windows (без VC++
# Redistributable, как в Sandbox) их нет, а на раннере они есть и скрыли бы ошибку.
$dumpbin = Get-ChildItem "${env:ProgramFiles}\Microsoft Visual Studio" -Recurse -Filter dumpbin.exe -ErrorAction SilentlyContinue |
  Where-Object { $_.FullName -match 'Hostx64\\x64' } | Select-Object -First 1
if (-not $dumpbin) { throw 'не найден dumpbin' }
foreach ($bin in Get-ChildItem $app -Recurse -Include *.exe, *.dll) {
  $deps = & $dumpbin.FullName /nologo /dependents $bin.FullName | ForEach-Object { $_.Trim() } |
    Where-Object { $_ -match '^(msvcp|vcruntime|concrt)\S*\.dll$' }
  foreach ($d in $deps) {
    if (-not (Test-Path (Join-Path $app $d))) { throw "$($bin.Name) требует $d, а его нет рядом с приложением" }
    Write-Host "$($bin.Name): $d рядом"
  }
}
$cmd = (Get-ItemProperty 'HKLM:\Software\Classes\fixerror\shell\open\command').'(default)'
if ($cmd -notlike "*fixerror.exe*") { throw "ссылки fixerror:// не зарегистрированы: $cmd" }
Done

Step 'Запуск приложения и один экземпляр'
$exe = Join-Path $app 'fixerror.exe'
Start-Process $exe | Out-Null
Start-Sleep -Seconds 15
$procs = @(Get-Process fixerror -ErrorAction SilentlyContinue)
if ($procs.Count -ne 1) { throw "после запуска процессов fixerror: $($procs.Count)" }
# Второй запуск со ссылкой должен передать её первому и выйти.
$second = Start-Process $exe -ArgumentList 'fixerror://install-config?url=https%3A%2F%2Fexample.invalid%2Fsub' -PassThru
if (-not $second.WaitForExit(15000)) { throw 'второй экземпляр не завершился' }
$procs = @(Get-Process fixerror -ErrorAction SilentlyContinue)
if ($procs.Count -ne 1) { throw "после второго запуска процессов fixerror: $($procs.Count)" }
$home_ = Join-Path $env:LOCALAPPDATA 'FixError'
if (-not (Test-Path $home_)) { throw "нет папки данных $home_" }
Get-ChildItem $home_ | Format-Table Name, Length
Stop-Process -Name fixerror -Force
Done

Step 'Ядро: TUN с маршрутами и уборка после остановки'
$dir = Join-Path $env:RUNNER_TEMP 'fx-core'
New-Item -ItemType Directory -Force $dir | Out-Null
@"
mode: rule
log-level: info
external-controller-unix: api.sock
proxies: []
rules:
  - MATCH,DIRECT
dns:
  enable: true
  enhanced-mode: fake-ip
  nameserver: [https://1.1.1.1/dns-query]
tun:
  enable: true
  device: FixError
  stack: gvisor
  auto-route: true
  auto-detect-interface: true
  strict-route: true
  dns-hijack: ['any:53']
  inet4-address: [172.19.0.1/30]
"@ | Set-Content -Encoding utf8 (Join-Path $dir 'config.yaml')
$core = Start-Process (Join-Path $app 'prizrak.exe') -ArgumentList '-d', $dir, '-f', (Join-Path $dir 'config.yaml') `
  -RedirectStandardOutput (Join-Path $dir 'out.log') -RedirectStandardError (Join-Path $dir 'err.log') -PassThru -WindowStyle Hidden
$up = $false
for ($i = 0; $i -lt 30; $i++) {
  Start-Sleep -Seconds 1
  if (Get-NetAdapter -Name 'FixError' -ErrorAction SilentlyContinue) { $up = $true; break }
}
Get-Content (Join-Path $dir 'out.log') -ErrorAction SilentlyContinue | Select-Object -Last 30
if (-not $up) { throw 'адаптер FixError не появился' }
# Трафик идёт через TUN (правило MATCH,DIRECT): страница открывается.
$r = Invoke-WebRequest -Uri 'https://www.gstatic.com/generate_204' -UseBasicParsing -TimeoutSec 20
if ($r.StatusCode -ne 204) { throw "через TUN: ответ $($r.StatusCode)" }
if (-not (Test-Path (Join-Path $dir 'api.sock'))) { throw 'нет сокета управления api.sock' }
# Жёсткая остановка, как при сбое приложения: адаптер и маршруты должны исчезнуть.
Stop-Process -Id $core.Id -Force
Start-Sleep -Seconds 3
if (Get-NetAdapter -Name 'FixError' -ErrorAction SilentlyContinue) { throw 'адаптер остался после остановки ядра' }
$r = Invoke-WebRequest -Uri 'https://www.gstatic.com/generate_204' -UseBasicParsing -TimeoutSec 20
if ($r.StatusCode -ne 204) { throw "после остановки ядра сеть не вернулась: $($r.StatusCode)" }
Done

Step 'Тихое удаление'
$un = Join-Path $app 'unins000.exe'
$p = Start-Process $un -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART' -Wait -PassThru
if ($p.ExitCode -ne 0) { throw "удаление: код $($p.ExitCode)" }
Start-Sleep -Seconds 3
if (Test-Path (Join-Path $app 'fixerror.exe')) { throw 'fixerror.exe остался после удаления' }
if (Test-Path 'HKLM:\Software\Classes\fixerror') { throw 'ссылки fixerror:// остались после удаления' }
Done
Write-Host 'Проверка Windows пройдена'
