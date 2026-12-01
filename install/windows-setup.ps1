<#
.SYNOPSIS
  AI 手離れキットの Windows 用セットアップ（WSL2 + Ubuntu を用意する）。

.DESCRIPTION
  PowerShell を「管理者として実行」で開いて実行します。
    .\install\windows-setup.ps1 -Check   # 表（○×）だけ出す。何も変えません
    .\install\windows-setup.ps1          # WSL2 と Ubuntu が無ければ入れる
  Windows 側の 1Password アプリは任意です（無くても進めます）。
#>
[CmdletBinding()]
param(
  [switch]$Check
)

$ErrorActionPreference = 'Stop'

function Test-Admin {
  $id = [Security.Principal.WindowsIdentity]::GetCurrent()
  (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-WslUbuntu {
  # wsl.exe の出力は UTF-16 なので、文字コードを合わせて読む。
  if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) { return @() }
  $previous = [Console]::OutputEncoding
  try {
    [Console]::OutputEncoding = [Text.Encoding]::Unicode
    $names = & wsl.exe --list --quiet 2>$null
  } catch {
    $names = @()
  } finally {
    [Console]::OutputEncoding = $previous
  }
  @($names | ForEach-Object { "$_".Trim([char]0, ' ', "`r", "`n") } | Where-Object { $_ -like 'Ubuntu*' })
}

function Test-Wsl2Default {
  if (-not (Get-Command wsl.exe -ErrorAction SilentlyContinue)) { return $false }
  $previous = [Console]::OutputEncoding
  try {
    [Console]::OutputEncoding = [Text.Encoding]::Unicode
    $status = (& wsl.exe --status 2>$null) -join "`n"
  } catch {
    return $false
  } finally {
    [Console]::OutputEncoding = $previous
  }
  # 英語・日本語どちらの表示でも「既定のバージョン: 2 / Default Version: 2」を拾う。
  $status -match '(?m)(Default Version|既定のバージョン)\s*[:：]\s*2'
}

function Test-OnePasswordApp {
  $paths = @(
    "$env:LOCALAPPDATA\1Password\app",
    "$env:ProgramFiles\1Password"
  )
  foreach ($p in $paths) { if (Test-Path $p) { return $true } }
  [bool](Get-Command 1password.exe -ErrorAction SilentlyContinue)
}

function Format-Mark($ok) { if ($ok) { '○' } else { '×' } }

function Show-Table {
  $ubuntu = Get-WslUbuntu
  $rows = @(
    [pscustomobject]@{ '項目' = 'Windows のバージョン';           '状態' = [Environment]::OSVersion.VersionString; '必須' = '' }
    [pscustomobject]@{ '項目' = '管理者として実行';               '状態' = Format-Mark (Test-Admin); '必須' = '入れる時だけ必要' }
    [pscustomobject]@{ '項目' = 'WSL（wsl.exe）';               '状態' = Format-Mark ([bool](Get-Command wsl.exe -ErrorAction SilentlyContinue)); '必須' = '必須' }
    [pscustomobject]@{ '項目' = 'WSL2 が既定';                  '状態' = Format-Mark (Test-Wsl2Default); '必須' = '必須' }
    [pscustomobject]@{ '項目' = 'Ubuntu';                       '状態' = $(if ($ubuntu.Count -gt 0) { "○ ($($ubuntu -join ', '))" } else { '×' }); '必須' = '必須' }
    [pscustomobject]@{ '項目' = '1Password アプリ（Windows 側）'; '状態' = Format-Mark (Test-OnePasswordApp); '必須' = '任意' }
  )
  $rows | Format-Table -AutoSize | Out-String | Write-Host
  return $ubuntu
}

$ubuntu = Show-Table
$wslReady = (Get-Command wsl.exe -ErrorAction SilentlyContinue) -and (Test-Wsl2Default) -and ($ubuntu.Count -gt 0)

if ($Check) {
  if (-not $wslReady) { Write-Host '不足があります。管理者の PowerShell で -Check なしで実行してください。' }
  exit ([int](-not $wslReady))
}

if (-not $wslReady) {
  if (-not (Test-Admin)) {
    Write-Host '管理者として実行されていません。PowerShell を右クリックして「管理者として実行」で開き直してください。'
    exit 1
  }
  Write-Host 'WSL2 と Ubuntu を入れます（wsl --install -d Ubuntu）。'
  & wsl.exe --install -d Ubuntu
  Write-Host ''
  Write-Host '入れ終わったら Windows を再起動し、スタートメニューから Ubuntu を開いて、ユーザー名とパスワードを決めてください。'
  Write-Host '再起動のあと、もう一度 -Check で表を確かめられます。'
} else {
  Write-Host 'WSL2 と Ubuntu は入っています。'
}

Write-Host ''
Write-Host '次の手順（Ubuntu を開いて入力します）:'
Write-Host '  1) git clone https://github.com/GScale-jp/ai-tebanare-kit.git ~/ai-tebanare-kit'
Write-Host '  2) cd ~/ai-tebanare-kit'
Write-Host '  3) bash install/install.sh --check     # 表で足りない道具を確かめる'
Write-Host '  4) bash install/install.sh             # 足りない道具を入れる（y で答える）'
Write-Host '  5) codex                               # Codex CLI のサインインも Ubuntu の中で行う'
Write-Host '作業は Ubuntu の ~/ 以下で行ってください（/mnt/c の下は遅く、権限の扱いも違います）。'
