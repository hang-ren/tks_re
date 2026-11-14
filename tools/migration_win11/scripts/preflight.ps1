# preflight.ps1 — Win11 迁移环境自查
# 用法: powershell -ExecutionPolicy Bypass -File preflight.ps1
$ErrorActionPreference = 'Continue'
$fail = 0
$warn = 0

function Ok($msg)   { Write-Host "  [OK]   $msg" -ForegroundColor Green }
function Bad($msg)  { Write-Host "  [缺失] $msg" -ForegroundColor Red; $script:fail++ }
function Warn($msg) { Write-Host "  [注意] $msg" -ForegroundColor Yellow; $script:warn++ }

Write-Host "`n=== 1. 系统架构 ===" -ForegroundColor Cyan
$arch = $env:PROCESSOR_ARCHITECTURE
Ok "架构: $arch"
if ($arch -eq 'ARM64') {
    Warn "检测到 ARM64。原版 TKS.exe 是 x86，需 x64 模拟层；建议用 x64 Windows"
}
$os = Get-CimInstance Win32_OperatingSystem
Ok "系统: $($os.Caption) build $($os.BuildNumber)"

Write-Host "`n=== 2. 32 位子系统 (WoW64) ===" -ForegroundColor Cyan
$wow = "$env:SystemRoot\SysWOW64"
if (Test-Path $wow) { Ok "SysWOW64 存在，可运行 32 位程序" }
else { Bad "SysWOW64 不存在，无法运行 32 位 PE" }

Write-Host "`n=== 3. Node.js ===" -ForegroundColor Cyan
$node = Get-Command node -ErrorAction SilentlyContinue
if ($node) {
    $v = & node --version 2>$null
    if ($v -match '^v24\.') { Ok "Node $v（与 mac 的 v24.22.2 兼容）" }
    elseif ($v -match '^v2[0-9]\.') { Warn "Node $v，建议 24.x 以匹配 mac" }
    else { Warn "Node $v，mac 上是 v24.22.2，版本差异可能导致插件 ABI 问题" }
} else { Bad "Node.js 未安装（需 24.x）" }

Write-Host "`n=== 4. Git ===" -ForegroundColor Cyan
if (Get-Command git -ErrorAction SilentlyContinue) {
    Ok "git $((& git --version) -replace 'git version ','')"
} else { Bad "Git 未安装" }

Write-Host "`n=== 5. Python ===" -ForegroundColor Cyan
if (Get-Command python -ErrorAction SilentlyContinue) {
    $pv = & python --version 2>&1
    if ($pv -match '3\.(1[1-9]|[2-9][0-9])') { Ok "Python: $pv" }
    else { Warn "Python: $pv（建议 3.11+）" }
} else { Bad "Python 未安装（需 3.11+）" }

Write-Host "`n=== 6. Godot ===" -ForegroundColor Cyan
$godot = Get-Command godot -ErrorAction SilentlyContinue
if ($godot) { Ok "godot 在 PATH" }
else {
    $found = Get-ChildItem -Path "C:\Program Files","$env:USERPROFILE\Downloads" -Filter "Godot*.exe" -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($found) { Ok "找到 Godot: $($found.FullName)" ; Warn "不在 PATH，需在 godot-bridge 里配置路径" }
    else { Bad "Godot 未找到（需 4.7 版本）" }
}

Write-Host "`n=== 7. DSH 配置目录 ===" -ForegroundColor Cyan
$dsh = "$env:USERPROFILE\.dsh"
if (Test-Path $dsh) {
    Ok ".dsh 存在: $dsh"
    if (Test-Path "$dsh\profiles\desktop\cordis.patch.yml") { Ok "cordis.patch.yml 已就位" }
    else { Warn "cordis.patch.yml 未就位，需按 README 阶段 2 复制" }
} else { Warn ".dsh 不存在，需先启动一次 DSH 生成，再覆盖配置" }

Write-Host "`n=== 8. 残留的 mac 绝对路径 ===" -ForegroundColor Cyan
$cfg = "$dsh\profiles\desktop\cordis.patch.yml"
$pkg = "$dsh\profiles\desktop\package.json"
$hit = 0
foreach ($f in @($cfg, $pkg)) {
    if (Test-Path $f) {
        $m = Select-String -Path $f -Pattern '/Users/tianzuoxin' -ErrorAction SilentlyContinue
        if ($m) { $hit += $m.Count; Write-Host "    $f : $($m.Count) 处" -ForegroundColor Yellow }
    }
}
if ($hit -gt 0) { Warn "共 $hit 处 mac 路径未替换，运行 fix-paths.ps1" }
else { Ok "未发现 mac 路径残留" }

Write-Host "`n=== 9. 原版游戏文件 ===" -ForegroundColor Cyan
$cands = @("$PWD\source\真三国群侠传\TKS.exe", "$PWD\..\source\真三国群侠传\TKS.exe")
$tks = $cands | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($tks) { Ok "TKS.exe 存在: $tks" }
else { Warn "未找到 TKS.exe，请确认项目路径或 phase 1 是否完成" }

Write-Host "`n=== 结果 ===" -ForegroundColor Cyan
if ($fail -eq 0 -and $warn -eq 0) { Write-Host "全部通过，可以进入阶段 1。" -ForegroundColor Green; exit 0 }
if ($fail -eq 0) { Write-Host "有 $warn 项需要注意，无阻塞项。" -ForegroundColor Yellow; exit 0 }
Write-Host "有 $fail 项缺失，需先解决。" -ForegroundColor Red
exit 1
