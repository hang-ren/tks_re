# fix-paths.ps1 — 把 DSH 配置里的 mac 绝对路径替换成 Win11 路径
# 用法:
#   powershell -ExecutionPolicy Bypass -File fix-paths.ps1 `
#       -ProjectRoot "D:\sanguo" -WorkbuddyDir "D:\dsh插件\dsh-connect-workbuddy-fixed"
#
# 不带参数时会先做 dry-run 预览，不写文件。
param(
    [string]$ProjectRoot = "",
    [string]$WorkbuddyDir = "",
    [switch]$Apply,
    [switch]$DisableQoderPlugins
)

$ErrorActionPreference = 'Stop'
$dsh = "$env:USERPROFILE\.dsh\profiles\desktop"
$cfg = "$dsh\cordis.patch.yml"
$pkg = "$dsh\package.json"

if (-not (Test-Path $cfg)) { Write-Host "找不到 $cfg" -ForegroundColor Red; exit 1 }

# node 路径
$nodeExe = $null
$n = Get-Command node -ErrorAction SilentlyContinue
if ($n) { $nodeExe = $n.Source } else { $nodeExe = "C:\Program Files\nodejs\node.exe" }

Write-Host "=== 替换规则 ===" -ForegroundColor Cyan
Write-Host "  node      -> $nodeExe"
Write-Host "  项目根    -> $(if($ProjectRoot){$ProjectRoot}else{'<未指定，跳过>'})"
Write-Host "  workbuddy -> $(if($WorkbuddyDir){$WorkbuddyDir}else{'<未指定，跳过>'})"
Write-Host "  Qoder插件 -> $(if($DisableQoderPlugins){'禁用并移除'}else{'保持不变(可能报错)'})"
Write-Host "  模式      -> $(if($Apply){'实际写入'}else{'DRY-RUN 预览'})"
Write-Host ""

$text = Get-Content $cfg -Raw -Encoding UTF8
$orig = $text

# 1. node 可执行文件
$text = $text -replace '/Users/tianzuoxin/\.nvm/versions/node/v[0-9.]+/bin/node', [Regex]::Escape($nodeExe).Replace('\','\\')
$text = $text.Replace('/Users/tianzuoxin/.nvm/versions/node/v24.22.2/bin/node', $nodeExe)

# 2. rea.mjs（如果 Win11 没装 rea-agents，整段注释掉更安全）
$text = $text.Replace('/Users/tianzuoxin/.nvm/versions/node/v24.22.2/lib/node_modules/rea-agents/scripts/rea.mjs',
                      "$env:APPDATA\npm\node_modules\rea-agents\scripts\rea.mjs")

# 3. 项目内 godot-mcp
if ($ProjectRoot) {
    $gm = Join-Path $ProjectRoot 'tools\godot-mcp\build\index.js'
    $text = $text.Replace('/Users/tianzuoxin/Desktop/sanguo/tools/godot-mcp/build/index.js', $gm)
}

# 4. Qoder 插件缓存（mac 专有）
if ($DisableQoderPlugins) {
    foreach ($p in @(
        '/Users/tianzuoxin/.qoder-cn/plugins/cache/qoder-marketplace/Presentations/0.1.4/runtime/server.cjs',
        '/Users/tianzuoxin/.qoder-cn/plugins/cache/qoder-marketplace/office-docx/0.4.0/runtime/server.cjs',
        '/Users/tianzuoxin/.qoder-cn/plugins/cache/qoder-marketplace/office-excel/0.1.2/runtime/server.cjs'
    )) {
        $text = $text.Replace($p, '<QODER_PLUGIN_DISABLED>')
    }
}

# 统计剩余 mac 路径
$left = ([regex]::Matches($text, '/Users/tianzuoxin[^"''\s]*')).Count

Write-Host "=== 结果 ===" -ForegroundColor Cyan
if ($text -eq $orig) { Write-Host "  没有可替换的内容（可能已经替换过）" -ForegroundColor Yellow }
else { Write-Host "  配置已变更" -ForegroundColor Green }
Write-Host "  剩余 mac 路径: $left 处" -ForegroundColor $(if($left -gt 0){'Yellow'}else{'Green'})

if ($left -gt 0) {
    Write-Host "  剩余项需手动处理：" -ForegroundColor Yellow
    [regex]::Matches($text, '/Users/tianzuoxin[^"''\s]*') | ForEach-Object { Write-Host "    $($_.Value)" }
}

# package.json 的 link 依赖
if ($WorkbuddyDir -and (Test-Path $pkg)) {
    $pt = Get-Content $pkg -Raw -Encoding UTF8
    $pt2 = $pt -replace '"link:/Users/tianzuoxin/Desktop/dsh插件/dsh-connect-workbuddy-fixed"',
                        ('"link:' + ($WorkbuddyDir -replace '\\','/') + '"')
    if ($pt2 -ne $pt) {
        Write-Host "  package.json link 依赖已更新" -ForegroundColor Green
        if ($Apply) { Set-Content -Path $pkg -Value $pt2 -Encoding UTF8NoBOM }
    }
}

if ($Apply) {
    $bak = "$cfg.bak-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
    Copy-Item $cfg $bak
    Write-Host "  已备份: $bak" -ForegroundColor Green
    Set-Content -Path $cfg -Value $text -Encoding UTF8NoBOM
    Write-Host "  已写入: $cfg" -ForegroundColor Green
    Write-Host ""
    Write-Host "下一步：重启 DSH，看是否还有路径报错。" -ForegroundColor Cyan
} else {
    Write-Host ""
    Write-Host "这是 DRY-RUN。确认无误后加 -Apply 实际写入。" -ForegroundColor Cyan
    Write-Host "例: .\fix-paths.ps1 -ProjectRoot D:\sanguo -WorkbuddyDir 'D:\dsh插件\dsh-connect-workbuddy-fixed' -DisableQoderPlugins -Apply"
}
