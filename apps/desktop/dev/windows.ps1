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
Say "WebView2 $($edge.pv) · 맑은 고딕 $(Test-Path C:/Windows/Fonts/malgun.ttf)"
Add-Type 'using System; using System.Runtime.InteropServices; public static class Sys { [DllImport("user32.dll", SetLastError = true)] public static extern bool SystemParametersInfo(uint action, int p, IntPtr v, uint f); }'
# 보통 PC 처럼 글자 다듬기(ClearType)를 켠다 — 러너는 꺼져 있다
[Sys]::SystemParametersInfo(0x4B, 1, [IntPtr]::Zero, 3) | Out-Null; [Sys]::SystemParametersInfo(0x200B, 0, [IntPtr]2, 3) | Out-Null
# 화면 배율(0 = 100%, 1 = 125%, 2 = 150%)
function Zoom($i) { Say "배율 바꾸기 $i → $([Sys]::SystemParametersInfo(0x9F, $i, [IntPtr]::Zero, 1))"; Start-Sleep 3 }

# ── 개발 서버 ──
$setup = Get-ChildItem $Out -Filter 'FreetifulAdmin-windows-*.exe' | Select-Object -First 1
$env:NEXT_PUBLIC_API_URL = 'http://127.0.0.1:47920'; $env:NEXT_TELEMETRY_DISABLED = '1'
$mock = Start-Process node -ArgumentList "`"$root/apps/desktop/dev/mock.mjs`"" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$Out/mock.txt" -RedirectStandardError "$Out/mock-err.txt"
$pub = "$root/apps/web/public/download"
New-Item -ItemType Directory -Force $pub | Out-Null
# 업데이트 시험용 안내(파일은 방금 만든 진짜 설치 파일) — 처음엔 '최신', 시험할 때 9.9.x 로 바꾼다
if ($setup) { Copy-Item $setup.FullName "$pub/test-update.exe" }
function Release($v, $sha) { @{ windows = @{ version = $v; url = '/download/test-update.exe'; sha256 = $sha; size = $setup.Length }; notes = '시험용' } | ConvertTo-Json | Set-Content "$pub/version.json" -Encoding utf8 }
if ($setup) { Release '1.0.0' ('0' * 64) }
$next = Start-Process node -ArgumentList "`"$root/node_modules/next/dist/bin/next`"", 'dev', '-p', '3350' -WorkingDirectory "$root/apps/web" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$Out/next.txt" -RedirectStandardError "$Out/next-err.txt"
foreach ($p in '/desk', '/desk/room/none', '/desk/calendar', '/desk/workspace', '/admin', '/download/version.json') {
  $code = 0
  for ($t = 0; $t -lt 60 -and $code -eq 0; $t++) { try { $code = (Invoke-WebRequest "http://localhost:3350$p" -UseBasicParsing -TimeoutSec 180).StatusCode } catch { if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode } else { Start-Sleep 2 } } }
  Say "개발 서버 $p → $code"
}

# ── 개발용 프로그램으로 한 바퀴 ──
$exe = "$win/bin/Debug/net48/FreetifulAdmin.exe"
$free = '--url', 'http://localhost:3350', '--downloads', "`"$down`"", '--control', "`"$ctl`""
$argv = $free + '--seed', "`"$root/apps/desktop/dev/seed.js`""
$main = '11111111-1111-4111-8111-111111111111'; $tf = '33333333-3333-4333-8333-333333333333'; $dm = '55555555-5555-4555-8555-555555555555'
function Alive { @(Get-Process FreetifulAdmin -ErrorAction SilentlyContinue).Count }
function Serve($n) { Start-Process node -ArgumentList "`"$root/node_modules/next/dist/bin/next`"", 'dev', '-p', '3350' -WorkingDirectory "$root/apps/web" -PassThru -WindowStyle Hidden -RedirectStandardOutput "$Out/next$n.txt" -RedirectStandardError "$Out/next$n-err.txt" }
if (Test-Path $exe) {
  # 로그인 화면 → (가짜 로그인으로) 톡방 · 방 · 메뉴마다
  Start-Process $exe -ArgumentList $free
  Start-Sleep 3; Shot '00-start'
  Say (Do-App 'wait 12000', 'state', 'shot 01-login', 'quit' 60); Start-Sleep 3
  Start-Process $exe -ArgumentList $argv
  Say (Do-App 'wait 14000', 'state', 'shot 02-talk' 60)
  $r = Do-App "notice $main", 'wait 6000', 'state', 'shot 03-room' 40; Say $r; Check '방 열기' ($r -match "보는 방 $main")
  Say (Do-App 'go calendar', 'wait 7000', 'shot 04-calendar', 'go workspace', 'wait 7000', 'shot 05-workspace', 'go admin', 'wait 15000', 'shot 06-admin' 90)
  Say (Do-App 'go talk', 'settings', 'wait 1200', 'shot 07-settings', 'key Control+W', 'wait 500' 40)

  # 방 창 두 개 · 늘 위에 · 보고 있는 방 글은 알림 없음 · 다른 방 글은 알림
  Say (Do-App "open $main", "open $dm", 'wait 8000', 'pin', 'wait 800', 'state', 'shot 08-windows' 40)
  Say (Do-App 'front 5555', 'wait 500'); Tell $dm 'u-cto' '지금 보고 있는 방이라 알림이 없어야 해요'; Start-Sleep 7
  $r = Do-App 'state'; Say $r; Check '보고 있는 방 글은 알림 없음' ($r -match '한데모 앞' -and $r -match '안 읽음 0' -and $r -match '알림 판 0')
  Tell $tf 'u-ceo' '다른 방 글은 알림이 떠야 해요'
  $r = Do-App 'popup', 'shot 09-notice', 'state'; Say $r; Check '다른 방 글은 알림' ($r -match 'popup → 알림 판 [1-9]' -and $r -match '안 읽음 1')

  # 두 줄 넘는 글 · 여러 장 쌓이기
  Tell $tf 'u-ceo' '긴 글은 두 줄까지 보이고 그다음은 줄임표가 나와야 해요. 이 글은 일부러 길게 쓴 견본이라 두 줄을 훌쩍 넘어가요.'; Tell $main 'u-cmo' '한 줄 글이에요'
  Say (Do-App 'front 5555', 'wait 7000', 'shot 09-notice-two')

  # 스크린샷 붙여넣기(진짜 클립보드 + 진짜 Ctrl+V) → 보내기(Enter)
  $bmp = New-Object System.Drawing.Bitmap 600, 380; $g = [System.Drawing.Graphics]::FromImage($bmp); $g.Clear([System.Drawing.Color]::FromArgb(220, 233, 255)); $g.FillRectangle([System.Drawing.Brushes]::DodgerBlue, 60, 60, 220, 40); $g.Dispose()
  [System.Windows.Forms.Clipboard]::SetImage($bmp)
  Say (Do-App 'rooms', "open $dm", 'wait 5000')
  Say (Do-App 'front 5555', 'wait 400', 'js win:5555 document.querySelector("textarea").focus(); return document.activeElement.tagName', 'send ^v', 'wait 2500', 'shot 10-paste', 'send {ENTER}', 'wait 4000')
  $r = Do-App 'js win:5555 return document.body.innerText.includes("보낼까요") + " " + document.querySelectorAll("[data-desk-log] img").length', 'state'; Say $r; Check '붙여넣은 그림 보내기' ($r -match 'false [1-9]')
  # 글 쓰고 Enter
  $r = Do-App 'js win:5555 document.querySelector("textarea").focus(); return 1', 'send hello', 'send +{ENTER}', 'send world', 'send {ENTER}', 'wait 3000', 'js win:5555 return document.querySelector("textarea").value === "" && /hello\nworld/.test(document.body.innerText)', 'shot 11-sent'; Say $r; Check 'Enter 보내기 · Shift+Enter 줄바꿈' ($r -match '→ true')
  # 파일 끌어다 놓기 → 보내기 → 눌러 보기 → 저장
  $drop = 'const dt=new DataTransfer(); dt.items.add(new File(["안녕하세요 견본 문서예요. ".repeat(40)],"견본 문서.txt",{type:"text/plain"})); const t=document.elementFromPoint(200,300)||document.body; for (const n of ["dragenter","dragover","drop"]) t.dispatchEvent(new DragEvent(n,{bubbles:true,cancelable:true,dataTransfer:dt})); return t.tagName'
  Say (Do-App "js win:5555 $drop", 'wait 2000', 'send {ENTER}', 'wait 4000', 'js win:5555 const e=[...document.querySelectorAll("*")].filter(x=>!x.children.length&&/견본 문서/.test(x.textContent)).pop(); (e.closest("button")||e).click(); return 1', 'wait 3000', 'shot 12-file', 'js win:5555 [...document.querySelectorAll("button")].filter(x=>x.textContent.trim()==="저장").pop().click(); return 1', 'wait 3000', 'shot 13-saved' 60)
  Say (Do-App 'js talk const f=document.createElement("iframe"); f.style.display="none"; f.src="/uploads/pic-1.svg?download=1"; document.body.append(f); return 1', 'wait 3000')
  $got = Get-ChildItem $down -File -ErrorAction SilentlyContinue
  Check "파일 받기: $($got.Name -join ', ')" (@($got).Count -ge 2)
  foreach ($g in $got) { Say "인터넷에서 받은 표시($($g.Name)): $((Get-Content $g.FullName -Stream Zone.Identifier -ErrorAction SilentlyContinue) -join ' ')" }
  # 바깥 링크 → 기본 브라우저
  Say (Do-App 'js win:5555 const a=document.createElement("a"); a.href="https://example.com/"; a.target="_blank"; document.body.append(a); a.click(); return 1', 'wait 4000')
  Check '바깥 링크는 기본 브라우저로' (@(Get-Process msedge, chrome -ErrorAction SilentlyContinue).Count -gt 0)
  Get-Process msedge, chrome -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

  # 창을 닫아도 남아서 새 글을 받는다 → 알림을 누르면 그 방
  Say (Do-App 'rooms', 'close', 'wait 1200', 'state', 'shot 14-hidden' 30)
  Tell $dm 'u-cto' '창을 닫아도 이 글이 알림으로 와야 해요'
  $r = Do-App 'wait 5000', 'popup', 'shot 15-closed-notice', 'state'; Say $r; Check '창을 닫은 채 새 글 알림' ($r -match '큰 창 숨김' -and $r -match '안 읽음 [1-9]' -and $r -match 'popup → 알림 판 [1-9]')
  $r = Do-App 'toast', 'wait 3000', 'state', 'shot 16-opened'; Say $r; Check '알림을 누르면 그 방' ($r -match "보는 방 $dm")

  # 단축키(진짜 자판)
  $r = Do-App 'send ^2', 'wait 1500', 'state'; Check 'Ctrl+2 캘린더' ($r -match '메뉴 Calendar')
  $r = Do-App 'send ^1', 'wait 1500', 'send ^k', 'wait 1200', 'js talk return document.activeElement.tagName + " " + (document.activeElement.placeholder || "")', 'state', 'shot 17-find'; Say $r; Check 'Ctrl+1 톡방 · Ctrl+K 찾기' ($r -match '메뉴 Talk' -and $r -match 'INPUT')

  # 하나만 실행 · 다시 켜면 그대로
  Start-Process $exe -ArgumentList $argv; Start-Sleep 4
  Check '하나만 실행' ((Alive) -eq 1)
  Say (Do-App "open $main", 'wait 1500', 'quit'); Start-Sleep 4
  Check '끝내기' ((Alive) -eq 0)
  Start-Process $exe -ArgumentList $argv; Start-Sleep 12
  $r = Do-App 'state', 'shot 18-again'; Say $r; Check '다시 켜면 방 창도 그대로' ($r -match '방 창 \[[^\]]')

  # 인터넷이 끊겼을 때 → 돌아왔을 때
  Stop-Process -Id $next.Id -Force; Get-NetTCPConnection -LocalPort 3350 -State Listen -ErrorAction SilentlyContinue | ForEach-Object { Stop-Process -Id $_.OwningProcess -Force -ErrorAction SilentlyContinue }
  Say (Do-App 'rooms', 'key F5', 'wait 5000', 'shot 19-offline')
  $next = Serve 2; Start-Sleep 40
  $r = Do-App 'wait 5000', 'js talk return document.querySelectorAll("[role=option]").length', 'shot 20-back'; Say $r; Check '인터넷이 돌아오면 저절로 다시' ($r -match '→ [1-9]\d*\n')

  # 켤 때 창 없이(자동 시작)
  Say (Do-App 'quit'); Start-Sleep 4
  Start-Process $exe -ArgumentList ($argv + '--autostart'); Start-Sleep 15
  Tell $main 'u-cmo' '자동 시작으로 켜져도 알림이 와야 해요'
  $r = Do-App 'popup', 'shot 21-autostart', 'state'; Say $r; Check '창 없이 켜진 채 새 글 알림' ($r -match '큰 창 숨김' -and $r -match 'popup → 알림 판 [1-9]')
  Keep

  # 고해상도 화면: 켜진 채 150% 로 바뀌었을 때 → 150% 에서 새로 켰을 때
  Say (Do-App 'show', "notice $main", 'wait 1500'); Zoom 2
  Say (Do-App 'wait 2500', 'state', 'shot 24-zoom-live', 'quit'); Start-Sleep 4
  Start-Process $exe -ArgumentList $argv; Start-Sleep 14
  Say (Do-App "open $dm", 'wait 5000', 'shot 25-zoom-room', 'rooms', 'settings', 'wait 1500'); Tell $tf 'u-ceo' '150% 화면에서 온 알림이에요'
  Say (Do-App 'popup', 'shot 26-zoom-settings', 'key Control+W', 'wait 300'); Zoom 0
  $r = Do-App 'wait 2500', 'state', 'shot 27-zoom-back'; Say $r
  Keep

  # 새 버전: 확인값이 틀린 파일은 안 깐다 → 맞는 9.9.9 는 받아서 확인하고 · 조용히 깔고 · 깔린 것이 켜진다
  if ($setup) {
    Release '9.9.8' ('0' * 64)
    $r = Do-App 'show', 'update', 'install', 'wait 5000', 'version'; Say $r; Check '확인값이 틀린 새 버전은 안 깖' ($r -match 'version → Failed' -and (Alive) -eq 1)
    Release '9.9.9' (Get-FileHash $setup.FullName -Algorithm SHA256).Hash.ToLower()
    Say (Do-App 'update', 'settings', 'wait 1500', 'shot 22-update', 'install', 'wait 300' 40)
    Start-Sleep 25; Shot '23-updated'
    $p = Get-Process FreetifulAdmin -ErrorAction SilentlyContinue
    Check "업데이트 뒤 깔린 프로그램이 켜짐: $($p.Path -join ', ')" ("$($p.Path)" -match 'Programs')
  }
  Keep
  Get-Process FreetifulAdmin -ErrorAction SilentlyContinue | Stop-Process -Force
} else { Check '개발용 프로그램 빌드' $false }

# ── 배포용 설치 파일 ──
# Start-Process -Wait 는 설치 뒤 켜진 프로그램까지 기다린다 → 그 프로세스만 기다린다
function Run-Setup($file, [string[]]$a) { $p = Start-Process $file -ArgumentList $a -PassThru; $null = $p.Handle; if (-not $p.WaitForExit(120000)) { Say '설치가 안 끝남'; return -1 }; return $p.ExitCode }
if ($setup) {
  # 사람이 하듯이: 열기 → [다음] → 끝 화면 → [종료] → 저절로 켜짐
  Start-Process $setup.FullName; Start-Sleep 5; Shot '30-setup'
  [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep 12; Shot '30-setup-done'
  [System.Windows.Forms.SendKeys]::SendWait('{ENTER}'); Start-Sleep 9; Shot '30-setup-opened'
  Check '설치 화면을 눌러 깔기 → 저절로 켜짐' ((Alive) -eq 1)
  Get-Process | Where-Object { $_.Name -like 'FreetifulAdmin*' } | Stop-Process -Force; Start-Sleep 1
  $quiet = '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART'
  $code = Run-Setup $setup.FullName ($quiet + "/LOG=`"$Out/setup-log.txt`"")
  Check "조용히 깔기(끝 $code)" ($code -eq 0)
  $app = "$env:LOCALAPPDATA/Programs/FreetifulAdmin"
  Say ((Get-ChildItem $app -Recurse -File | ForEach-Object { "$($_.FullName.Substring($app.Length)) $($_.Length)" }) -join "`n")
  Say "바로 가기: $((Get-ChildItem "$env:APPDATA/Microsoft/Windows/Start Menu/Programs", ([Environment]::GetFolderPath('Desktop')) -Filter *.lnk -ErrorAction SilentlyContinue).Name -join ', ')"
  Start-Sleep 14; Shot '31-installed'
  Check '깔린 프로그램이 켜져 있음' ((Alive) -eq 1)
  $code = Run-Setup $setup.FullName $quiet
  Start-Sleep 6; Check "켜진 채 덮어 깔기(끝 $code)" ($code -eq 0 -and (Alive) -eq 1)
  # 자동 시작 값이 있어도 지울 때 같이 없어지나
  Set-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name FreetifulDesk -Value 'x'
  $un = Get-ChildItem $app -Filter 'unins*.exe' | Select-Object -First 1
  $code = Run-Setup $un.FullName ('/VERYSILENT', '/SUPPRESSMSGBOXES'); Start-Sleep 8
  $left = (Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue).FreetifulDesk
  Check '지우기(프로그램 · 로그인 정보 · 자동 시작)' (-not (Test-Path "$app/FreetifulAdmin.exe") -and -not (Test-Path "$env:LOCALAPPDATA/Freetiful/Desk") -and -not $left)
} else { Check '설치 파일' $false }

Stop-Process -Id $mock.Id, $next.Id -Force -ErrorAction SilentlyContinue
Say '끝'
