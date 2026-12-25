# 윈도 러너에서 프로그램을 진짜로 켜 보고 화면을 찍는다 — 가짜 서버(dev/mock.mjs)와 개발 서버(next dev)를 띄우고 개발용 빌드로 한 바퀴,
# 그다음 배포용 설치 파일을 깔고 · 켜고 · 지운다. 결과는 전부 $Out 에(설치 파일 · 캡처 · 기록). 어느 하나가 실패해도 끝까지 간다.
param([string]$Out)
$ErrorActionPreference = 'Continue'
$root = (Resolve-Path "$PSScriptRoot/../../..").Path
$win = "$root/apps/desktop/windows"
$ctl = "$env:RUNNER_TEMP/ctl"; $down = "$env:RUNNER_TEMP/down"
New-Item -ItemType Directory -Force $Out, $ctl, $down | Out-Null
$note = "$Out/result.txt"
function Say($t) { $l = "$(Get-Date -Format HH:mm:ss) $t"; Write-Host $l; Add-Content -Path $note -Value $l -Encoding utf8 }
function Check($what, $ok) { Say ("{0} {1}" -f $(if ($ok) { '[됨]' } else { '[안 됨]' }), $what) }

Add-Type -AssemblyName System.Windows.Forms, System.Drawing
function Shot($n) {
  $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $i = New-Object System.Drawing.Bitmap $b.Width, $b.Height
  $g = [System.Drawing.Graphics]::FromImage($i)
  $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size)
  $i.Save("$Out/$n.png"); $g.Dispose(); $i.Dispose()
}
$script:n = 0
# 개발용 프로그램에 할 일을 주고 끝날 때까지 기다린다 → 마지막 줄들
function Do-App([string[]]$lines, [int]$sec = 60) {
  $script:n++
  $before = if (Test-Path "$ctl/log.txt") { (Get-Content "$ctl/log.txt" -Encoding utf8).Count } else { 0 }
  [IO.File]::WriteAllLines("$ctl/cmd.new", $lines + "mark $script:n")
  Move-Item "$ctl/cmd.new" "$ctl/cmd" -Force
  $end = (Get-Date).AddSeconds($sec)
  while ((Get-Date) -lt $end) {
    Start-Sleep -Milliseconds 300
    if ((Test-Path "$ctl/log.txt") -and (Select-String -Path "$ctl/log.txt" -SimpleMatch "> mark $script:n " -Quiet -Encoding utf8)) { break }
  }
  $all = Get-Content "$ctl/log.txt" -Encoding utf8
  return ($all | Select-Object -Skip $before) -join "`n"
}
function Tell($room, $from, $body) {
  $j = [Text.Encoding]::UTF8.GetBytes((@{ room = $room; from = $from; body = $body } | ConvertTo-Json -Compress))
  Invoke-RestMethod -Method Post -Uri http://127.0.0.1:47920/__say -Body $j -ContentType 'application/json' | Out-Null
}
function Keep { Get-ChildItem $ctl -Filter *.png | Move-Item -Destination $Out -Force; Copy-Item "$ctl/log.txt" "$Out/app-log.txt" -Force -ErrorAction SilentlyContinue }

powershell -NoProfile -Command 'Set-DisplayResolution -Width 1600 -Height 1000 -Force' 2>&1 | Out-Null
powershell -NoProfile -Command 'Set-DisplayResolution -Width 1920 -Height 1080 -Force' 2>&1 | Out-Null
Say "화면 $([System.Windows.Forms.Screen]::PrimaryScreen.Bounds) · $((Get-CimInstance Win32_OperatingSystem).Caption)"
$edge = Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' -ErrorAction SilentlyContinue
Say "WebView2 $($edge.pv)"

# ── 개발 서버 ──
$setup = Get-ChildItem $Out -Filter 'FreetifulAdmin-windows-*.exe' | Select-Object -First 1
$env:NEXT_PUBLIC_API_URL = 'http://127.0.0.1:47920'; $env:NEXT_TELEMETRY_DISABLED = '1'
$mock = Start-Process node -ArgumentList "`"$root/apps/desktop/dev/mock.mjs`"" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$Out/mock.txt" -RedirectStandardError "$Out/mock-err.txt"
$pub = "$root/apps/web/public/download"
New-Item -ItemType Directory -Force $pub | Out-Null
if ($setup) {
  # 업데이트 시험용 — 9.9.9 라고 적힌 안내(파일은 방금 만든 진짜 설치 파일)
  Copy-Item $setup.FullName "$pub/test-update.exe"
  @{ windows = @{ version = '9.9.9'; url = '/download/test-update.exe'; sha256 = (Get-FileHash $setup.FullName -Algorithm SHA256).Hash.ToLower(); size = $setup.Length }; notes = '시험용' } | ConvertTo-Json | Set-Content "$pub/version.json" -Encoding utf8
}
$next = Start-Process node -ArgumentList "`"$root/node_modules/next/dist/bin/next`"", 'dev', '-p', '3350' -WorkingDirectory "$root/apps/web" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$Out/next.txt" -RedirectStandardError "$Out/next-err.txt"
foreach ($p in '/desk', '/desk/room/none', '/desk/calendar', '/desk/workspace', '/admin', '/download/version.json') {
  $code = 0
  for ($t = 0; $t -lt 60 -and $code -eq 0; $t++) { try { $code = (Invoke-WebRequest "http://localhost:3350$p" -UseBasicParsing -TimeoutSec 180).StatusCode } catch { if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode } else { Start-Sleep 2 } } }
  Say "개발 서버 $p → $code"
}

# ── 개발용 프로그램으로 한 바퀴 ──
$exe = "$win/bin/Debug/net48/FreetifulAdmin.exe"
$argv = '--url', 'http://localhost:3350', '--seed', "`"$root/apps/desktop/dev/seed.js`"", '--downloads', "`"$down`"", '--control', "`"$ctl`""
$main = '11111111-1111-4111-8111-111111111111'; $dm = '55555555-5555-4555-8555-555555555555'
if (Test-Path $exe) {
  Start-Process $exe -ArgumentList $argv
  Start-Sleep 5; Shot '00-start'
  Say (Do-App 'wait 20000', 'state', 'shot 01-talk' 60)
  Say (Do-App "notice $main", 'wait 6000', 'state', 'shot 02-room' 40)
  Say (Do-App "open $main", "open $dm", 'wait 9000', 'pin', 'wait 800', 'state', 'shot 03-windows' 40)
  Say (Do-App 'go calendar', 'wait 9000', 'shot 04-calendar', 'go workspace', 'wait 9000', 'shot 05-workspace', 'go admin', 'wait 15000', 'shot 06-admin', 'state' 90)
  Say (Do-App 'go talk', 'settings', 'wait 1200', 'shot 07-settings', 'key Control+W', 'wait 500', 'state' 40)

  # 창을 닫아도 남아서 새 글을 받는다
  Say (Do-App 'close', 'wait 1500', 'state', 'shot 08-hidden' 30)
  Tell $dm 'u-cto' '창을 닫아도 이 글이 알림으로 와야 해요'; Start-Sleep 8
  $r = Do-App 'state', 'shot 09-notice'; Say $r; Check '창을 닫은 채 새 글 알림' ($r -match '알림 판 [1-9]')
  $r = Do-App 'toast', 'wait 3000', 'state', 'shot 10-opened'; Say $r

  # 단축키(진짜 자판 신호) · 파일 받기
  $r = Do-App 'show', 'wait 1000', 'send ^2', 'wait 1500', 'state', 'send ^1', 'wait 1500', 'send ^k', 'wait 1200', 'js talk return document.activeElement.tagName + " " + (document.activeElement.placeholder || "")', 'state', 'shot 11-find'; Say $r
  Say (Do-App 'js talk location.href = "/uploads/pic-1.svg?download=1"; return 1', 'wait 5000', 'shot 12-download')
  $got = Get-ChildItem $down -File -ErrorAction SilentlyContinue
  Check "파일 받기: $($got.Name -join ', ')" ($got.Count -gt 0)
  foreach ($g in $got) { Say "인터넷에서 받은 표시: $((Get-Content $g.FullName -Stream Zone.Identifier -ErrorAction SilentlyContinue) -join ' ')" }

  # 하나만 실행 · 다시 켜면 그대로
  Start-Process $exe -ArgumentList $argv; Start-Sleep 4
  Check '하나만 실행' (@(Get-Process FreetifulAdmin -ErrorAction SilentlyContinue).Count -eq 1)
  Say (Do-App "open $main", 'wait 1500', 'quit'); Start-Sleep 4
  Check '끝내기' (@(Get-Process FreetifulAdmin -ErrorAction SilentlyContinue).Count -eq 0)
  Start-Process $exe -ArgumentList $argv; Start-Sleep 14
  $r = Do-App 'state', 'shot 13-again'; Say $r; Check '다시 켜면 방 창도 그대로' ($r -match '방 창 \[[^\]]')

  # 인터넷이 끊겼을 때 → 돌아왔을 때
  Stop-Process -Id $next.Id -Force; Get-NetTCPConnection -LocalPort 3350 -State Listen -ErrorAction SilentlyContinue | ForEach-Object { Stop-Process -Id $_.OwningProcess -Force -ErrorAction SilentlyContinue }
  Say (Do-App 'key F5', 'wait 5000', 'shot 14-offline', 'state')
  $next = Start-Process node -ArgumentList "`"$root/node_modules/next/dist/bin/next`"", 'dev', '-p', '3350' -WorkingDirectory "$root/apps/web" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$Out/next2.txt" -RedirectStandardError "$Out/next2-err.txt"
  Start-Sleep 45
  Say (Do-App 'wait 5000', 'state', 'shot 15-back')

  # 켤 때 창 없이(자동 시작)
  Say (Do-App 'quit'); Start-Sleep 4
  Start-Process $exe -ArgumentList ($argv + '--autostart'); Start-Sleep 18
  Tell $main 'u-cmo' '자동 시작으로 켜져도 알림이 와야 해요'; Start-Sleep 9
  $r = Do-App 'state', 'shot 16-autostart'; Say $r; Check '창 없이 켜진 채 새 글 알림' ($r -match '큰 창 숨김' -and $r -match '알림 판 [1-9]')
  Keep

  # 새 버전: 개발 서버의 9.9.9 를 보고 → 받아서 확인하고 → 조용히 깔고 → 깔린 것이 켜진다
  if ($setup) {
    Say (Do-App 'show', 'update', 'settings', 'wait 1500', 'shot 17-update', 'install', 'wait 300' 40)
    Start-Sleep 25; Shot '18-updated'
    $p = Get-Process FreetifulAdmin -ErrorAction SilentlyContinue
    Check "업데이트 뒤 깔린 프로그램이 켜짐: $($p.Path -join ', ')" ($p.Path -match 'Programs')
  }
  Keep
  Get-Process FreetifulAdmin -ErrorAction SilentlyContinue | Stop-Process -Force
} else { Check '개발용 프로그램 빌드' $false }

# ── 배포용 설치 파일 ──
if ($setup) {
  Start-Process $setup.FullName; Start-Sleep 5; Shot '20-setup'
  Get-Process | Where-Object { $_.Name -like 'FreetifulAdmin-windows*' } | Stop-Process -Force; Start-Sleep 1
  $p = Start-Process $setup.FullName -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', "/LOG=`"$Out/setup-log.txt`"" -PassThru -Wait
  Check "조용히 깔기(끝 $($p.ExitCode))" ($p.ExitCode -eq 0)
  $app = "$env:LOCALAPPDATA/Programs/FreetifulAdmin"
  Say ((Get-ChildItem $app -Recurse -File | ForEach-Object { "$($_.FullName.Substring($app.Length)) $($_.Length)" }) -join "`n")
  Say "바로 가기: $((Get-ChildItem "$env:APPDATA/Microsoft/Windows/Start Menu/Programs", ([Environment]::GetFolderPath('Desktop')) -Filter *.lnk -ErrorAction SilentlyContinue).Name -join ', ')"
  Start-Sleep 14; Shot '21-installed'
  Check '깔린 프로그램이 켜져 있음' (@(Get-Process FreetifulAdmin -ErrorAction SilentlyContinue).Count -eq 1)
  # 켜져 있는 채로 덮어 깔기
  $p = Start-Process $setup.FullName -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART' -PassThru -Wait
  Start-Sleep 5; Check "켜진 채 덮어 깔기(끝 $($p.ExitCode))" ($p.ExitCode -eq 0 -and @(Get-Process FreetifulAdmin -ErrorAction SilentlyContinue).Count -eq 1)
  $un = Get-ChildItem $app -Filter 'unins*.exe' | Select-Object -First 1
  Start-Process $un.FullName -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES' -Wait; Start-Sleep 4
  Check '지우기(프로그램 · 로그인 정보)' (-not (Test-Path "$app/FreetifulAdmin.exe") -and -not (Test-Path "$env:LOCALAPPDATA/Freetiful/Desk"))
} else { Check '설치 파일' $false }

Stop-Process -Id $mock.Id, $next.Id -Force -ErrorAction SilentlyContinue
Get-ChildItem "$env:TEMP" -Filter 'log.txt' -ErrorAction SilentlyContinue | Copy-Item -Destination "$Out/temp-log.txt" -ErrorAction SilentlyContinue
Say '끝'
