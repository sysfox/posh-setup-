#Requires -Version 5.1
<#
.SYNOPSIS
    一键修复/安装 Oh-My-Posh 完整配置（主题 + 功能增强）

.DESCRIPTION
    1. 修复 Windows Store 版 Oh-My-Posh 的主题路径问题
    2. 复制所有内置主题到用户可控目录
    3. 生成 1_shell.ps1 主配置（含 omp-theme 切换器）
    4. 增强高颜值主题：自动注入 git / python / executiontime 段

.PARAMETER Theme
    默认主题名，默认 powerlevel10k_rainbow

.PARAMETER EnhanceOnly
    仅执行主题增强，跳过复制和配置文件生成

.EXAMPLE
    .\Install-PoshSetup.ps1
    .\Install-PoshSetup.ps1 -Theme catppuccin_mocha
    .\Install-PoshSetup.ps1 -EnhanceOnly
#>
param(
    [string]$Theme = "powerlevel10k_rainbow",
    [switch]$EnhanceOnly
)

$ErrorActionPreference = "Stop"
$ThemeDir = "$env:USERPROFILE\.config\oh-my-posh\themes"

# ========================
# 1. 诊断 oh-my-posh
# ========================
function Test-OhMyPosh {
    $cmd = Get-Command oh-my-posh -ErrorAction SilentlyContinue
    if (-not $cmd) {
        Write-Host "[ERROR] Oh-My-Posh 未安装。运行：winget install JanDeDobbeleer.OhMyPosh" -ForegroundColor Red
        exit 1
    }
    Write-Host "[OK] Oh-My-Posh 已安装: $($cmd.Source)" -ForegroundColor Green
    return $cmd
}

# ========================
# 2. 复制主题到用户目录
# ========================
function Copy-BuiltInThemes {
    param([string]$OmpSource)

    # Windows Store 安装路径模式
    $windowsApps = "C:\Program Files\WindowsApps"
    $storePath = Get-ChildItem -Path $windowsApps -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like "ohmyposh.cli_*" } |
        Select-Object -First 1

    $sourceThemes = if ($storePath) {
        Join-Path $storePath.FullName "themes"
    } elseif (Test-Path "C:\ProgramData\chocolatey\lib\oh-my-posh\themes") {
        "C:\ProgramData\chocolatey\lib\oh-my-posh\themes"
    } elseif (Test-Path "$env:LOCALAPPDATA\Programs\oh-my-posh\themes") {
        "$env:LOCALAPPDATA\Programs\oh-my-posh\themes"
    } else {
        # 尝试从 oh-my-posh 自身获取
        $ver = (oh-my-posh version).Trim()
        $guess = "$windowsApps\ohmyposh.cli_$ver`_x64__ohmyposh\themes"
        if (Test-Path $guess) { $guess } else { $null }
    }

    if (-not $sourceThemes -or -not (Test-Path $sourceThemes)) {
        Write-Host "[WARN] 无法定位内置主题目录，尝试通过 oh-my-posh 导出..." -ForegroundColor Yellow
        # 兜底：用 winget 路径或提示用户
        Write-Host "请手动确认路径，或运行: oh-my-posh config migrate glyphs --write" -ForegroundColor Cyan
        return $false
    }

    if (-not (Test-Path $ThemeDir)) {
        New-Item -ItemType Directory -Path $ThemeDir -Force | Out-Null
    }

    $existing = (Get-ChildItem $ThemeDir -Filter "*.omp.json" -ErrorAction SilentlyContinue).Count
    if ($existing -lt 50) {
        Write-Host "[INFO] 正在复制内置主题到 $ThemeDir ..." -ForegroundColor Cyan
        Copy-Item -Path "$sourceThemes\*.omp.json" -Destination $ThemeDir -Force
        $count = (Get-ChildItem $ThemeDir -Filter "*.omp.json").Count
        Write-Host "[OK] 已复制 $count 个主题" -ForegroundColor Green
    } else {
        Write-Host "[OK] 主题目录已有 $existing 个主题，跳过复制" -ForegroundColor Green
    }
    return $true
}

# ========================
# 3. 生成 1_shell.ps1
# ========================
function Write-ShellConfig {
    param([string]$DefaultTheme)

    $configPath = "$env:USERPROFILE\1_shell.ps1"

    $content = @'
# =========================
# 1_shell v5 (Auto-Generated)
# =========================

# Fix console encoding
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

# ---------- Oh My Posh ----------
$ThemeDir = "$env:USERPROFILE\.config\oh-my-posh\themes"
$ThemeName = "{DEFAULT_THEME}"
$theme = "$ThemeDir\$ThemeName.omp.json"

if (Get-Command oh-my-posh -ErrorAction SilentlyContinue) {
    if (Test-Path $theme) {
        oh-my-posh init pwsh --config $theme | Invoke-Expression
    } else {
        oh-my-posh init pwsh | Invoke-Expression
        Write-Host "[WARN] Theme '$ThemeName' not found, using default" -ForegroundColor Yellow
    }
} else {
    Write-Host "[ERROR] Oh My Posh not installed. Run: winget install JanDeDobbeleer.OhMyPosh" -ForegroundColor Red
}

# ---------- Quick Theme Switcher ----------
function omp-theme {
    param([string]$Name)
    $t = "$ThemeDir\$Name.omp.json"
    if (Test-Path $t) {
        oh-my-posh init pwsh --config $t | Invoke-Expression
        Write-Host "Switched to theme: $Name" -ForegroundColor Green
    } else {
        Write-Host "Theme '$Name' not found in $ThemeDir" -ForegroundColor Red
        Write-Host "Available themes with [git+python+exec]:"
        @("atomic","bubbles","bubblesextra","chips","hunk","huvix","jandedobbeleer","kali","kushal","lightgreen","night-owl","nu4a","peru","powerlevel10k_rainbow","slim","slimfat","smoothie","tiwahu","velvet","catppuccin_mocha","tokyonight_storm","dracula") | ForEach-Object { Write-Host "  $_" }
    }
}

# ---------- PSReadLine ----------
if (Get-Module PSReadLine -ListAvailable) {
    Import-Module PSReadLine
    Set-PSReadLineOption -PredictionSource History
    Set-PSReadLineOption -PredictionViewStyle ListView
}

# ---------- Terminal Icons ----------
if (Get-Module -ListAvailable -Name Terminal-Icons) {
    Import-Module Terminal-Icons
}

# ---------- zoxide ----------
if (Get-Command zoxide -ErrorAction SilentlyContinue) {
    Invoke-Expression (& { (zoxide init powershell | Out-String) })
}

# ---------- Aliases ----------
Set-Alias ll Get-ChildItem -ErrorAction SilentlyContinue
Set-Alias g git -ErrorAction SilentlyContinue
Set-Alias c code -ErrorAction SilentlyContinue

# ---------- Flag ----------
$env:POSH_LOADED = "1"
'@ -replace '{DEFAULT_THEME}', $DefaultTheme

    Set-Content -Path $configPath -Value $content -Encoding UTF8
    Write-Host "[OK] 配置文件已生成: $configPath" -ForegroundColor Green

    # 确保 $PROFILE 引用了它
    $profileDir = Split-Path $PROFILE -Parent
    if (-not (Test-Path $profileDir)) {
        New-Item -ItemType Directory -Path $profileDir -Force | Out-Null
    }
    if (-not (Test-Path $PROFILE)) {
        Set-Content -Path $PROFILE -Value ". `$HOME\1_shell.ps1" -Encoding UTF8
        Write-Host "[OK] PowerShell profile 已创建并指向 1_shell.ps1" -ForegroundColor Green
    } elseif ((Get-Content $PROFILE -Raw) -notmatch "1_shell") {
        Add-Content -Path $PROFILE -Value "`n. `$HOME\1_shell.ps1" -Encoding UTF8
        Write-Host "[OK] 已在 `$PROFILE 中添加 1_shell.ps1 引用" -ForegroundColor Green
    }
}

# ========================
# 4. 增强主题（注入段）
# ========================
function Enhance-Theme {
    param([string]$FilePath, [scriptblock]$Modifier)

    $json = Get-Content $FilePath -Raw -Encoding UTF8 | ConvertFrom-Json
    & $Modifier $json
    $json | ConvertTo-Json -Depth 20 | Set-Content $FilePath -Encoding UTF8
}

function Add-CatppuccinEnhancements {
    param($json)
    # 检查是否已有 right block
    $rightBlock = $json.blocks | Where-Object { $_.alignment -eq "right" }
    if (-not $rightBlock) {
        $newBlock = [PSCustomObject]@{
            alignment = "right"
            segments  = @(
                [PSCustomObject]@{ type = "python"; style = "plain"; foreground = "#A6E3A1"; template = " {{ .Full }} " }
                [PSCustomObject]@{ type = "executiontime"; style = "plain"; foreground = "#6C7086"; template = "{{ .FormattedMs }}" }
            )
            type      = "prompt"
        }
        $json.blocks += $newBlock
    }
}

function Add-TokyoNightEnhancements {
    param($json)
    $rightBlock = $json.blocks | Where-Object { $_.alignment -eq "right" }
    if ($rightBlock) {
        $hasExec = $rightBlock.segments | Where-Object { $_.type -eq "executiontime" }
        if (-not $hasExec) {
            $rightBlock.segments += [PSCustomObject]@{
                type       = "executiontime"
                style      = "plain"
                foreground = "p:pastal-grey"
                template   = "{{ .FormattedMs }}"
            }
        }
    }
}

function Add-DraculaEnhancements {
    param($json)
    $rprompt = $json.blocks | Where-Object { $_.type -eq "rprompt" }
    if ($rprompt) {
        $hasPython = $rprompt.segments | Where-Object { $_.type -eq "python" }
        $hasExec = $rprompt.segments | Where-Object { $_.type -eq "executiontime" }
        if (-not $hasPython) {
            $rprompt.segments += [PSCustomObject]@{
                background       = "#50fa7b"
                foreground       = "#282a36"
                invert_powerline = $true
                leading_diamond  = ""
                style            = "diamond"
                template         = "  {{ .Full }} "
                trailing_diamond = ""
                type             = "python"
            }
        }
        if (-not $hasExec) {
            $rprompt.segments += [PSCustomObject]@{
                background       = "#6272a4"
                foreground       = "#f8f8f2"
                invert_powerline = $true
                leading_diamond  = ""
                style            = "diamond"
                template         = " {{ .FormattedMs }} "
                trailing_diamond = ""
                type             = "executiontime"
            }
        }
    }
}

# ========================
# 主流程
# ========================
Write-Host "`n========================================" -ForegroundColor Cyan
Write-Host "  Oh-My-Posh Setup Wizard" -ForegroundColor Cyan
Write-Host "========================================`n" -ForegroundColor Cyan

$omp = Test-OhMyPosh

if (-not $EnhanceOnly) {
    $copied = Copy-BuiltInThemes -OmpSource $omp.Source
    Write-ShellConfig -DefaultTheme $Theme
}

# 增强主题
$enhanced = @()
@{
    "catppuccin_mocha.omp.json"   = ${function:Add-CatppuccinEnhancements}
    "tokyonight_storm.omp.json"   = ${function:Add-TokyoNightEnhancements}
    "dracula.omp.json"            = ${function:Add-DraculaEnhancements}
}.GetEnumerator() | ForEach-Object {
    $file = Join-Path $ThemeDir $_.Key
    if (Test-Path $file) {
        try {
            Enhance-Theme -FilePath $file -Modifier $_.Value
            Write-Host "[OK] 已增强: $($_.Key)" -ForegroundColor Green
            $enhanced += $_.Key
        } catch {
            Write-Host "[ERR] 增强失败 $($_.Key): $_" -ForegroundColor Red
        }
    } else {
        Write-Host "[SKIP] 未找到: $($_.Key)" -ForegroundColor DarkGray
    }
}

Write-Host "`n========================================" -ForegroundColor Green
Write-Host "  配置完成！" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Green
Write-Host "默认主题: $Theme" -ForegroundColor White
Write-Host "增强主题: $($enhanced -join ', ')" -ForegroundColor White
Write-Host "`n请关闭并重新打开 PowerShell 生效。" -ForegroundColor Yellow
Write-Host "切换主题: omp-theme catppuccin_mocha" -ForegroundColor Cyan
