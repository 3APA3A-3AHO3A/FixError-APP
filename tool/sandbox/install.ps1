# Запускается внутри Windows Sandbox при входе (fixerror.wsb): тихо ставит
# FixError и открывает его. Если рядом лежит sub.txt со ссылкой на подписку,
# подписка добавляется через ссылку fixerror://install-config (буфер обмена
# в песочнице выключен, вводить длинную ссылку руками неудобно).
$ErrorActionPreference = 'Stop'
$src = 'C:\fixerror'
$setup = Get-ChildItem $src -Filter '*Setup*.exe' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (-not $setup) {
  Start-Process notepad.exe -ArgumentList "$src" | Out-Null
  throw "В $src нет установщика FixError-*Setup.exe"
}
Start-Process $setup.FullName -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART' -Wait
$exe = Join-Path $env:ProgramFiles 'FixError\fixerror.exe'
Start-Process $exe | Out-Null
$sub = Join-Path $src 'sub.txt'
if (Test-Path $sub) {
  $url = (Get-Content $sub -Raw).Trim()
  if ($url) {
    Start-Sleep -Seconds 8
    Start-Process $exe -ArgumentList ('fixerror://install-config?url=' + [uri]::EscapeDataString($url)) | Out-Null
  }
}
