<#
  AI Agent 检测器 v1.0
  单文件 WinForms 工具：盘点本机 CLI / 桌面 / WebUI 三类 AI Agent，以及技能（Skills）与 MCP 服务。
  只读扫描；仅在你点「检查更新」时才联网查询版本号；升级必须逐项确认。
  用法：AI Agent 检测器.cmd  |  or  pwsh -File AIAgentScanner.ps1
#>
param(
    [switch]$CreateShortcut
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$ScriptDir = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$LogPath = Join-Path $ScriptDir 'scanner.log'
$CacheDir = Join-Path $ScriptDir 'cache'

function Write-Log([string]$msg) {
    try {
        if (-not (Test-Path $ScriptDir)) { return }
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')  $msg" | Add-Content -Path $LogPath -Encoding utf8
    } catch { }
}

function Get-RoundPath([single]$x, [single]$y, [single]$w, [single]$h, [single]$r) {
    $d = $r * 2
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $p.AddArc($x, $y, $d, $d, 180, 90)
    $p.AddArc($x + $w - $d, $y, $d, $d, 270, 90)
    $p.AddArc($x + $w - $d, $y + $h - $d, $d, $d, 0, 90)
    $p.AddArc($x, $y + $h - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}

function Set-RoundRegion($ctrl, [int]$radius) {
    $p = Get-RoundPath 0 0 $ctrl.Width $ctrl.Height $radius
    $ctrl.Region = New-Object System.Drawing.Region($p)
}

# ---------- 创建快捷方式 ----------
function New-Shortcut {
    $ico = Join-Path $ScriptDir 'app.ico'
    if (-not (Test-Path $ico)) {
        $bmp = New-Object System.Drawing.Bitmap 64, 64
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.SmoothingMode = 'AntiAlias'
        $g.TextRenderingHint = 'ClearTypeGridFit'
        $g.Clear([System.Drawing.Color]::Transparent)
        $path = Get-RoundPath 2 2 60 60 14
        $brush = New-Object System.Drawing.SolidBrush ([System.Drawing.ColorTranslator]::FromHtml('#2F6BFF'))
        $g.FillPath($brush, $path)
        $f = New-Object System.Drawing.Font 'Segoe UI', 20, ([System.Drawing.FontStyle]::Bold)
        $sf = New-Object System.Drawing.StringFormat
        $sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
        $g.DrawString('AI', $f, [System.Drawing.Brushes]::White, (New-Object System.Drawing.RectangleF 0, 0, 64, 60), $sf)
        $h = $bmp.GetHicon()
        $icon = [System.Drawing.Icon]::FromHandle($h)
        $fs = [System.IO.File]::Create($ico)
        $icon.Save($fs)
        $fs.Close()
        $g.Dispose(); $bmp.Dispose(); $icon.Dispose()
    }
    $cmd = Join-Path $ScriptDir 'AI Agent 检测器.cmd'
    $lnk = Join-Path $ScriptDir 'AI Agent 检测器.lnk'
    $ws = New-Object -ComObject WScript.Shell
    $s = $ws.CreateShortcut($lnk)
    $s.TargetPath = $cmd
    $s.WorkingDirectory = $ScriptDir
    $s.WindowStyle = 7
    $s.Description = 'AI Agent 检测器'
    $s.IconLocation = "$ico,0"
    $s.Save()
    return $lnk
}

if ($CreateShortcut) {
    try {
        $lnk = New-Shortcut
        Write-Host "已创建快捷方式：$lnk"
        exit 0
    } catch {
        Write-Host "创建失败：$($_.Exception.Message)"
        exit 1
    }
}

# ---------- STA 保护 ----------
if ([System.Threading.Thread]::CurrentThread.GetApartmentState() -ne [System.Threading.ApartmentState]::STA) {
    try {
        $exe = (Get-Process -Id $PID).Path
        Start-Process -FilePath $exe -ArgumentList @('-STA', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    } catch { }
    exit
}

[System.Windows.Forms.Application]::SetHighDpiMode([System.Windows.Forms.HighDpiMode]::SystemAware)
[System.Windows.Forms.Application]::EnableVisualStyles()

# ============================================================
#  扫描引擎（在独立 runspace 中执行，源码以字符串形式传入）
# ============================================================
$EngineSource = @'
param($Sync, $Arg)

function R2([string]$p, $c) {    if (-not $p) { return $p }
    $p = $p.Replace('~', $c.UserProfile)
    $p = $p.Replace('%APPDATA%', $c.AppData)
    $p = $p.Replace('%LOCALAPPDATA%', $c.LocalAppData)
    $p = $p.Replace('%PROGRAMFILES%', $c.ProgramFiles)
    return $p
}

function New-A {
    param(
        [string]$Id, [string]$Name, [string]$Vendor, [string]$Cat,
        [string[]]$Cmd = @(), [string[]]$Bin = @(), [string[]]$Cfg = @(),
        [string[]]$Reg = @(), [string]$RegEx = '', [string[]]$Proc = @(),
        [int[]]$Ports = @(), [string]$Fp = '',
        [string]$Npm = '', [string]$Pypi = '', [string]$Repo = '',
        [string]$Upd = 'none', [string]$Url = '', [string]$Guard = '',
        [string]$VerCmd = '', [string]$VerFile = '', [string]$UpdHint = '', [string]$UpdCmd = ''
    )
    [pscustomobject]@{
        Id = $Id; Name = $Name; Vendor = $Vendor; Cat = $Cat
        Cmd = $Cmd; Bin = $Bin; Cfg = $Cfg; Reg = $Reg; RegEx = $RegEx; Proc = $Proc
        Ports = $Ports; Fp = $Fp; Npm = $Npm; Pypi = $Pypi; Repo = $Repo
        Upd = $Upd; Url = $Url; Guard = $Guard; VerCmd = $VerCmd; VerFile = $VerFile; UpdHint = $UpdHint; UpdCmd = $UpdCmd
    }
}

function Get-Catalog {
    @(
        New-A -Id 'claude' -Name 'Claude Code' -Vendor 'Anthropic' -Cat 'CLI' -Cmd 'claude' -Cfg '~\.claude' -Npm '@anthropic-ai/claude-code' -Upd 'npm'
        New-A -Id 'codex' -Name 'OpenAI Codex' -Vendor 'OpenAI' -Cat 'CLI' -Cmd 'codex' -Cfg '~\.codex' -Npm '@openai/codex' -Repo 'openai/codex' -Upd 'npm'
        New-A -Id 'gemini' -Name 'Gemini CLI' -Vendor 'Google' -Cat 'CLI' -Cmd 'gemini' -Cfg '~\.gemini' -Npm '@google/gemini-cli' -Repo 'google-gemini/gemini-cli' -Upd 'npm'
        New-A -Id 'qwen' -Name 'Qwen Code' -Vendor '阿里云' -Cat 'CLI' -Cmd 'qwen' -Cfg '~\.qwen' -Npm '@qwen-code/qwen-code' -Upd 'npm'
        New-A -Id 'copilot' -Name 'GitHub Copilot CLI' -Vendor 'GitHub' -Cat 'CLI' -Cmd @('copilot','gh-copilot') -Cfg @('~\.copilot','~\.config\github-copilot') -Npm '@github/copilot' -Upd 'npm'
        New-A -Id 'aider' -Name 'Aider' -Vendor '开源' -Cat 'CLI' -Cmd 'aider' -Bin '~\.local\bin' -Cfg '~\.aider' -Pypi 'aider-chat' -Upd 'uv'
        New-A -Id 'opencode' -Name 'OpenCode' -Vendor 'SST' -Cat 'CLI' -Cmd 'opencode' -Cfg '~\.config\opencode' -Npm 'opencode-ai' -Upd 'npm'
        New-A -Id 'pi' -Name 'Pi Agent' -Vendor 'Earendil' -Cat 'CLI' -Cmd 'pi' -Bin '~\.pi\agent\bin' -Cfg '~\.pi\agent' -Guard '~\.pi\agent' -Npm '@earendil-works/pi-coding-agent' -VerFile '~\.pi\agent\install\current-version' -UpdHint 'Pi 为受管安装，请用自带更新器（重新运行官方安装脚本，或 pi 内置的更新命令）升级' -UpdCmd 'pi update self'
        New-A -Id 'droid' -Name 'Factory Droid' -Vendor 'Factory' -Cat 'CLI' -Cmd 'droid' -Cfg '~\.factory' -Guard '~\.factory'
        New-A -Id 'grok' -Name 'Grok Build' -Vendor 'xAI' -Cat 'CLI' -Cmd 'grok' -Cfg '~\.grok' -Guard '~\.grok'
        New-A -Id 'kimi' -Name 'Kimi Code' -Vendor '月之暗面' -Cat 'CLI' -Cmd 'kimi' -Cfg '~\.kimi-code' -Guard '~\.kimi-code'
        New-A -Id 'amp' -Name 'Amp' -Vendor 'Sourcegraph' -Cat 'CLI' -Cmd 'amp' -Cfg '~\.amp' -Guard '~\.amp'
        New-A -Id 'muse' -Name 'Muse Code' -Vendor '开源' -Cat 'CLI' -Cmd 'muse' -Cfg '~\.config\muse' -Guard '~\.config\muse'
        New-A -Id 'hermes' -Name 'Hermes Agent' -Vendor '开源' -Cat 'CLI' -Cmd 'hermes' -Cfg '~\.hermes' -Guard '~\.hermes'
        New-A -Id 'omp' -Name 'Oh My Pi' -Vendor '开源' -Cat 'CLI' -Cmd 'omp' -Cfg '~\.omp\agent' -Guard '~\.omp\agent'
        New-A -Id 'goose' -Name 'Goose' -Vendor 'Block' -Cat 'CLI' -Cmd 'goose' -Cfg '~\.config\goose'
        New-A -Id 'openhands' -Name 'OpenHands' -Vendor 'All Hands AI' -Cat 'CLI' -Cmd 'openhands' -Cfg '~\.openhands'
        New-A -Id 'crush' -Name 'Crush' -Vendor 'Charm' -Cat 'CLI' -Cmd 'crush' -Cfg '~\.config\crush'
        New-A -Id 'cursor-agent' -Name 'Cursor Agent' -Vendor 'Cursor' -Cat 'CLI' -Cmd 'cursor-agent' -Cfg '~\.cursor'
        New-A -Id 'kiro' -Name 'Kiro CLI' -Vendor 'AWS' -Cat 'CLI' -Cmd @('kiro-cli','kiro') -Cfg '~\.kiro'
        New-A -Id 'aish' -Name 'AI Shell' -Vendor 'Microsoft' -Cat 'CLI' -Cmd 'aish' -Cfg '~\.aish'
        New-A -Id 'aichat' -Name 'Aichat' -Vendor '开源' -Cat 'CLI' -Cmd 'aichat' -Bin '~\.local\bin' -Cfg '~\.config\aichat' -Pypi 'aichat' -Upd 'uv'
        New-A -Id 'sgpt' -Name 'Shell-GPT' -Vendor '开源' -Cat 'CLI' -Cmd 'sgpt' -Bin '~\.local\bin' -Cfg '~\.config\shell_gpt' -Pypi 'shell-gpt' -Upd 'uv'
        New-A -Id 'mods' -Name 'Mods' -Vendor 'Charm' -Cat 'CLI' -Cmd 'mods' -Cfg '~\.config\mods'
        New-A -Id 'cn' -Name 'Continue CLI' -Vendor 'Continue' -Cat 'CLI' -Cmd 'cn' -Cfg '~\.continue'
        New-A -Id 'browser-use' -Name 'Browser Use' -Vendor '开源' -Cat 'CLI' -Cmd @('browser-use','bu','browser') -Bin '~\.local\bin' -Cfg '~\.config\browseruse' -Pypi 'browser-use' -Upd 'uv'

        New-A -Id 'doubao-work' -Name '豆包工作' -Vendor '字节跳动' -Cat 'Desktop' -Reg '豆包工作|DoubaoWork' -Cfg '%LOCALAPPDATA%\DoubaoWork' -Proc 'DoubaoWork'
        New-A -Id 'doubao' -Name '豆包' -Vendor '字节跳动' -Cat 'Desktop' -Reg '豆包' -RegEx '输入法|IME|豆包工作|DoubaoWork' -Cfg '%LOCALAPPDATA%\Doubao' -Proc 'Doubao'
        New-A -Id 'workbuddy' -Name 'WorkBuddy（国内版）' -Vendor '腾讯' -Cat 'Desktop' -Reg '^WorkBuddy [0-9]' -Cfg '~\.workbuddy' -Proc 'WorkBuddy-app'
        New-A -Id 'workbuddy-global' -Name 'WorkBuddy AI（国际版）' -Vendor '腾讯' -Cat 'Desktop' -Reg '^WorkBuddy AI' -Cfg '%LOCALAPPDATA%\Programs\WorkBuddyAI' -Proc 'WorkBuddyAI'
        New-A -Id 'cherry' -Name 'Cherry Studio' -Vendor 'Cherry' -Cat 'Desktop' -Reg 'Cherry Studio' -Cfg '%APPDATA%\CherryStudio' -Proc 'CherryStudio' -Repo 'CherryHQ/cherry-studio'
        New-A -Id 'dsh' -Name 'DeepSeek Harness' -Vendor '深度求索' -Cat 'Desktop' -Reg 'DeepSeek Harness' -Cfg '%APPDATA%\@deepseek-ai'
        New-A -Id 'opencode-desktop' -Name 'OpenCode Desktop' -Vendor 'OpenCode' -Cat 'Desktop' -Reg '^OpenCode [0-9]' -Proc 'OpenCode'
        New-A -Id 'openofficeai' -Name 'OpenOfficeAI 办公智能助手' -Vendor 'OpenOfficeAI' -Cat 'Desktop' -Reg 'OpenOfficeAI'
        New-A -Id 'penguin' -Name 'Penguin Harness' -Vendor 'Prism-Shadow' -Cat 'Desktop' -Reg 'PenguinHarness' -Cfg '%LOCALAPPDATA%\Programs\PenguinHarness' -Proc 'PenguinHarness' -Repo 'Prism-Shadow/penguin-harness'
        New-A -Id 'cursor' -Name 'Cursor' -Vendor 'Anysphere' -Cat 'Desktop' -Reg '^Cursor' -Cfg '~\.cursor' -Proc 'Cursor'
        New-A -Id 'windsurf' -Name 'Windsurf' -Vendor 'Codeium' -Cat 'Desktop' -Reg 'Windsurf' -Proc 'Windsurf'
        New-A -Id 'trae' -Name 'Trae' -Vendor '字节跳动' -Cat 'Desktop' -Reg 'Trae' -Proc 'Trae'
        New-A -Id 'lmstudio' -Name 'LM Studio' -Vendor 'LM Studio' -Cat 'Desktop' -Reg 'LM Studio' -Cfg '%LOCALAPPDATA%\Programs\LM Studio' -Proc @('LM Studio','lms') -Ports 1234
        New-A -Id 'jan' -Name 'Jan' -Vendor 'Menlo' -Cat 'Desktop' -Reg '^Jan'
        New-A -Id 'chatbox' -Name 'Chatbox' -Vendor 'Chatbox' -Cat 'Desktop' -Reg 'Chatbox'
        New-A -Id 'anythingllm' -Name 'AnythingLLM' -Vendor 'Mintplex' -Cat 'Desktop' -Reg 'AnythingLLM' -Ports 3001
        New-A -Id 'claude-desktop' -Name 'Claude 桌面版' -Vendor 'Anthropic' -Cat 'Desktop' -Reg '^Claude' -Cfg '%APPDATA%\Claude'
        New-A -Id 'vscode' -Name 'Visual Studio Code' -Vendor 'Microsoft' -Cat 'Desktop' -Reg 'Visual Studio Code' -Proc 'Code'
        New-A -Id 'qwen-app' -Name '通义千问' -Vendor '阿里云' -Cat 'Desktop' -Reg '通义|Qwen' -Cfg '%LOCALAPPDATA%\qwen-work-cn-updater'

        New-A -Id 'open-webui' -Name 'Open WebUI' -Vendor '开源' -Cat 'WebUI' -Ports @(8080,3000) -Fp 'Open WebUI'
        New-A -Id 'dify' -Name 'Dify' -Vendor 'LangGenius' -Cat 'WebUI' -Ports @(5001,3000) -Fp 'Dify'
        New-A -Id 'comfyui' -Name 'ComfyUI' -Vendor '开源' -Cat 'WebUI' -Ports 8188 -Fp 'ComfyUI'
        New-A -Id 'sillytavern' -Name 'SillyTavern' -Vendor '开源' -Cat 'WebUI' -Ports 8000 -Fp 'SillyTavern'
        New-A -Id 'librechat' -Name 'LibreChat' -Vendor '开源' -Cat 'WebUI' -Ports 3080 -Fp 'LibreChat'
        New-A -Id 'flowise' -Name 'Flowise' -Vendor '开源' -Cat 'WebUI' -Ports 3000 -Fp 'Flowise'
        New-A -Id 'textgen' -Name 'Text Generation WebUI' -Vendor '开源' -Cat 'WebUI' -Ports 7860 -Fp 'Text generation'
        New-A -Id 'dsh-web' -Name 'DeepSeek Harness WebUI' -Vendor '深度求索' -Cat 'WebUI' -Cmd 'dsh' -Cfg '%APPDATA%\@deepseek-ai\dsh-desktop' -Ports @(3000,3080) -Fp 'DeepSeek Harness' -Npm '@deepseek-ai/dsh' -Upd 'npm' -UpdHint '在终端执行 npm i -g @deepseek-ai/dsh@latest'
        New-A -Id 'ollama' -Name 'Ollama' -Vendor 'Ollama' -Cat 'Desktop' -Reg '^Ollama' -Cmd 'ollama' -Cfg '~\.ollama' -Proc @('ollama', 'ollama app') -Ports 11434 -Fp 'Ollama is running' -Repo 'ollama/ollama' -VerCmd '--version' -UpdHint '下载 ollama.com/download 的安装包覆盖安装，或在终端执行 winget upgrade Ollama.Ollama' -UpdCmd 'winget upgrade Ollama.Ollama'
        New-A -Id 'lmstudio-server' -Name 'LM Studio 本地服务' -Vendor 'LM Studio' -Cat 'WebUI' -Ports 1234 -Fp 'LM Studio'
        New-A -Id 'anythingllm-web' -Name 'AnythingLLM 服务' -Vendor 'Mintplex' -Cat 'WebUI' -Ports 3001 -Fp 'AnythingLLM'
    )
}

function CmpNum([string]$a, [string]$b) {
    $x = @(); $y = @()
    foreach ($m in [regex]::Matches([string]$a, '\d+')) { $x += [int]$m.Value }
    foreach ($m in [regex]::Matches([string]$b, '\d+')) { $y += [int]$m.Value }
    $n = [Math]::Max($x.Count, $y.Count)
    for ($i = 0; $i -lt $n; $i++) {
        $p = 0; $q = 0
        if ($i -lt $x.Count) { $p = $x[$i] }
        if ($i -lt $y.Count) { $q = $y[$i] }
        if ($p -lt $q) { return -1 }
        if ($p -gt $q) { return 1 }
    }
    return 0
}

function Get-CmdInfo([string]$n) {
    try {
        $r = Get-Command -Name $n -CommandType Application, ExternalScript -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($r) { return $r.Source }
    } catch { }
    return $null
}

function Get-FileVer([string]$path) {
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { return '' }
    try {
        $i = Get-Item -LiteralPath $path -ErrorAction Stop
        if ($i.VersionInfo.ProductVersion) { return [string]$i.VersionInfo.ProductVersion }
        if ($i.VersionInfo.FileVersion) { return [string]$i.VersionInfo.FileVersion }
    } catch { }
    return ''
}

function Get-NpmPkgVer([string]$pkg, $c) {
    if (-not $pkg) { return '' }
    $roots = @(
        (Join-Path $c.AppData 'npm\node_modules'),
        (Join-Path $c.ProgramFiles 'nodejs\node_modules'),
        (Join-Path $c.LocalAppData 'npm\node_modules')
    )
    foreach ($r in $roots) {
        $pj = Join-Path $r ($pkg + '\package.json')
        if (Test-Path -LiteralPath $pj) {
            try {
                $j = Get-Content -LiteralPath $pj -Raw | ConvertFrom-Json
                return [string]$j.version
            } catch { }
        }
    }
    return ''
}

# 从文本文件里取第一个版本号（用于 ~\.pi\agent\install\current-version 这类落地文件）
function Get-TextVer([string]$path) {
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { return '' }
    try {
        $f = Get-Item -LiteralPath $path -ErrorAction Stop
        if ($f.PSIsContainer -or $f.Length -gt 4096) { return '' }
        $txt = Get-Content -LiteralPath $path -Raw -ErrorAction Stop
        $m = [regex]::Match([string]$txt, '\d+\.\d+(?:\.\d+)?(?:[-+][0-9A-Za-z.\-]+)?')
        if ($m.Success) { return $m.Value }
    } catch { }
    return ''
}

# 桌面应用（Electron 系）自带 app-update.yml，里面写着更新源，可直接当“最新版本”来源
# 返回 "<更新源URL>|<频道>"，读不到返回空串
function Get-AppFeed([string]$dir) {
    if (-not $dir -or -not (Test-Path -LiteralPath $dir)) { return '' }
    try {
        $i = Get-Item -LiteralPath $dir -Force -ErrorAction Stop
        if (-not $i.PSIsContainer) { $dir = Split-Path -Parent $dir }
    } catch { }
    $cands = @('resources\app-update.yml', 'resources\app-update.yaml', 'app-update.yml', 'resources\update.yml', 'update.yml')
    foreach ($n in $cands) {
        $f = Join-Path $dir $n
        if (-not (Test-Path -LiteralPath $f)) { continue }
        $txt = ''
        try { $txt = Get-Content -LiteralPath $f -Raw -ErrorAction Stop } catch { continue }
        $u = [regex]::Match($txt, '(?m)^\s*url\s*:\s*([^\r\n#]*)').Groups[1].Value.Trim().Trim("'", '"')
        $ch = [regex]::Match($txt, '(?m)^\s*channel\s*:\s*([^\r\n#]*)').Groups[1].Value.Trim().Trim("'", '"')
        $pr = [regex]::Match($txt, '(?m)^\s*provider\s*:\s*([^\r\n#]*)').Groups[1].Value.Trim()
        if ($u) { return (($u.TrimEnd('/')) + '|' + $ch) }
    }
    return ''
}

# 读 electron-updater 的 latest*.yml 取最新版本号
function Get-FeedVer([string]$ref) {
    if (-not $ref) { return '' }
    $parts = ([string]$ref) -split '\|', 2
    $base = $parts[0].TrimEnd('/')
    $ch = 'latest'
    if ($parts.Count -gt 1 -and $parts[1]) { $ch = [string]$parts[1] }
    $names = @()
    if ($ch -ne 'latest') { $names += ($ch + '.yml'); $names += ('latest-' + $ch + '.yml') }
    $names += 'latest.yml'
    $names += 'latest-win.yml'
    foreach ($n in $names) {
        try {
            $r = Invoke-WebRequest -Uri ($base + '/' + $n) -TimeoutSec 10 -UseBasicParsing -Headers @{ 'User-Agent' = 'AIAgentScanner/1.0' } -ErrorAction Stop
            $txt = $r.Content
            if ($txt -is [byte[]]) { $txt = [System.Text.Encoding]::UTF8.GetString($txt) }
            $m = [regex]::Match([string]$txt, '(?m)^\s*version\s*:\s*([^\r\n#]+)')
            if ($m.Success) { return $m.Groups[1].Value.Trim().Trim("'", '"') }
        } catch { }
    }
    return ''
}

function Get-GithubVer([string]$repo) {
    if (-not $repo) { return '' }
    $hdr = @{ 'User-Agent' = 'AIAgentScanner/1.0' }
    try {
        $t = [string](Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/releases/latest" -TimeoutSec 8 -Headers $hdr).tag_name
        if ($t) { return ($t -replace '^v', '') }
    } catch { }
    try {
        $tags = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/tags?per_page=1" -TimeoutSec 8 -Headers $hdr
        if ($tags -and $tags.Count -gt 0) { return ([string]$tags[0].name -replace '^v', '') }
    } catch { }
    return ''
}

# 跑一个 --version 类命令抓版本（合并 stdout/stderr，5 秒超时）
function Get-ProcVer([string]$exe, [string]$verArg) {
    if (-not $exe -or -not (Test-Path -LiteralPath $exe)) { return '' }
    $tmpO = Join-Path $env:TEMP ("ais_v_" + [guid]::NewGuid().ToString('N') + ".txt")
    try {
        $args = ''
        if ($verArg) { $args = $verArg }
        $p = Start-Process -FilePath $exe -ArgumentList $args -RedirectStandardOutput $tmpO -RedirectStandardError ($tmpO + '.err') `
            -NoNewWindow -PassThru -ErrorAction Stop
        $null = $p.WaitForExit(5000)
        if (-not $p.HasExited) { try { $p.Kill() } catch { } }
        $txt = ''
        foreach ($t in @($tmpO, $tmpO + '.err')) {
            if (Test-Path -LiteralPath $t) {
                try { $txt += (Get-Content -LiteralPath $t -Raw -ErrorAction SilentlyContinue) } catch { }
            }
        }
        $m = [regex]::Match([string]$txt, '(?i)(?:version|v)\D{0,4}(\d+\.\d+(?:\.\d+)?(?:[-+][0-9A-Za-z.\-]+)?)')
        if ($m.Success) { return $m.Groups[1].Value }
        $m2 = [regex]::Match([string]$txt, '\d+\.\d+(?:\.\d+)?(?:[-+][0-9A-Za-z.\-]+)?')
        if ($m2.Success) { return $m2.Value }
    } catch { }
    finally {
        foreach ($t in @($tmpO, $tmpO + '.err')) { try { Remove-Item -LiteralPath $t -Force -ErrorAction SilentlyContinue } catch { } }
    }
    return ''
}

function Get-RegRows {
    $rows = @()
    $keys = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    foreach ($k in $keys) {
        try {
            $rows += Get-ItemProperty -Path $k -ErrorAction SilentlyContinue |
                Where-Object { $_.DisplayName } |
                Select-Object DisplayName, DisplayVersion, InstallLocation, Publisher, DisplayIcon
        } catch { }
    }
    return $rows
}

function Get-HttpSample([int]$port) {
    $cl = $null
    try {
        $h = New-Object System.Net.Http.HttpClientHandler
        $h.UseProxy = $false
        $h.AllowAutoRedirect = $true
        $cl = New-Object System.Net.Http.HttpClient($h)
        $cl.Timeout = [TimeSpan]::FromMilliseconds(700)
        $body = $cl.GetStringAsync("http://127.0.0.1:$port/").Result
        if ($body) {
            if ($body.Length -gt 2500) { return $body.Substring(0, 2500) }
            return $body
        }
    } catch { } finally { if ($cl) { $cl.Dispose() } }
    return $null
}

function Read-SkillMeta([string]$p) {
    $txt = ''
    try { $txt = [System.IO.File]::ReadAllText($p, [System.Text.Encoding]::UTF8) } catch { return $null }
    if ($txt.Length -gt 8000) { $txt = $txt.Substring(0, 8000) }
    $fm = ''
    $m = [regex]::Match($txt, '(?s)^\uFEFF?---\s*\r?\n(.{0,6000}?)\r?\n---')
    if ($m.Success) {
        $fm = $m.Groups[1].Value
    } else {
        $lines = @($txt -split "`r?`n")
        $fm = ($lines | Select-Object -First 25) -join "`n"
    }
    $name = ''; $desc = ''; $ver = ''
    $arr = @($fm -split "`r?`n")
    for ($i = 0; $i -lt $arr.Count; $i++) {
        $line = $arr[$i]
        if (-not $name -and $line -match '^name:\s*(.+)$') { $name = $matches[1].Trim([char[]]@(' ', '"', "'")) }
        elseif (-not $ver -and $line -match '^version:\s*(.+)$') { $ver = $matches[1].Trim([char[]]@(' ', '"', "'")) }
        elseif (-not $desc -and $line -match '^description:\s*(.*)$') {
            $v = $matches[1].Trim()
            if ($v -match '^[>|][-+]?$') {
                $buf = @()
                for ($j = $i + 1; $j -lt $arr.Count; $j++) {
                    $nx = $arr[$j]
                    if ($nx -match '^\S') { break }
                    if ($nx.Trim()) { $buf += $nx.Trim() }
                }
                $desc = ($buf -join ' ')
            } else {
                $desc = $v.Trim([char[]]@(' ', '"', "'"))
            }
        }
    }
    if ($desc.Length -gt 90) { $desc = $desc.Substring(0, 88) + '…' }
    return [pscustomobject]@{ Name = $name; Desc = $desc; Version = $ver }
}

function To-Hash($o) {
    if ($null -eq $o) { return $null }
    if ($o -is [System.Collections.IDictionary]) { return $o }
    if ($o -is [System.Management.Automation.PSCustomObject]) {
        $h = @{}
        foreach ($p in $o.PSObject.Properties) { $h[$p.Name] = To-Hash $p.Value }
        return $h
    }
    if ($o -is [System.Collections.IEnumerable] -and -not ($o -is [string])) {
        $arr = @(); foreach ($x in $o) { $arr += ,(To-Hash $x) }
        return $arr
    }
    return $o
}

function Read-JsonFile([string]$p) {
    try {
        $len = (Get-Item -LiteralPath $p).Length
        if ($len -gt 8388608) { return $null }
        $txt = [System.IO.File]::ReadAllText($p, [System.Text.Encoding]::UTF8)
        if (-not $txt.Trim()) { return $null }
        try { return (To-Hash ($txt | ConvertFrom-Json)) } catch { }
        $t2 = [regex]::Replace($txt, '(?m)^\s*//.*$', '')
        $t2 = [regex]::Replace($t2, '(?s)/\*.*?\*/', '')
        $t2 = [regex]::Replace($t2, ',(\s*[}\]])', '$1')
        try { return (To-Hash ($t2 | ConvertFrom-Json)) } catch { }
    } catch { }
    return $null
}

function Read-TomlServers([string]$p) {
    $out = @{}
    $cur = $null
    try { $lines = Get-Content -LiteralPath $p -ErrorAction Stop } catch { return $out }
    foreach ($l in $lines) {
        if ($l -match '^\s*\[(?:mcp_servers|mcp\.servers)\.(.+?)\]\s*$') {
            $cur = $matches[1].Trim([char[]]@('"', ' ', "'"))
            $out[$cur] = @{}
            continue
        }
        if ($l -match '^\s*\[') { $cur = $null; continue }
        if ($cur -and $l -match '^\s*(command|args|url|enabled|type|name)\s*=\s*(.+?)\s*$') {
            $out[$cur][$matches[1]] = $matches[2].Trim([char[]]@('"', ' '))
        }
    }
    return $out
}

function Invoke-ScanFull {
    param($Sync, $Arg)
    $c = $Arg.Ctx
    $cat = Get-Catalog

    $reg = @()
    try { $reg = Get-RegRows } catch { }
    $procList = @()
    try { $procList = @([System.Diagnostics.Process]::GetProcesses() | ForEach-Object { $_.ProcessName }) } catch { }

    $listen = @()
    try {
        $listen = @([System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() |
            ForEach-Object { [int]$_.Port } | Sort-Object -Unique)
    } catch { }
    $listenSet = @{}
    foreach ($p in $listen) { $listenSet[$p] = $true }

    $candPorts = @()
    foreach ($a in $cat) { foreach ($p in $a.Ports) { $candPorts += [int]$p } }
    $http = @{}
    foreach ($p in ($candPorts | Sort-Object -Unique)) {
        if ($listenSet.ContainsKey([int]$p)) {
            $b = Get-HttpSample ([int]$p)
            if ($b) { $http[[int]$p] = $b }
        }
    }

    $i = 0
    foreach ($a in $cat) {
        $i++
        if ($i % 8 -eq 1) { $Sync.Queue.Enqueue(@{ Kind = 'phase'; Data = "正在检测 $($a.Name)…" }) }

        $status = '未发现'
        $exe = ''
        $ver = ''
        $ev = @()
        $cfgHit = $null
        foreach ($p in $a.Cfg) {
            $cp = R2 $p $c
            if (Test-Path -LiteralPath $cp) { $cfgHit = $cp; break }
        }

        if ($a.Cat -eq 'CLI') {
            $bin = $null
            foreach ($n in $a.Cmd) {
                $s = Get-CmdInfo $n
                if ($s) { $bin = $s; break }
            }
            if (-not $bin) {
                foreach ($d in $a.Bin) {
                    $dd = R2 $d $c
                    if (-not (Test-Path -LiteralPath $dd)) { continue }
                    foreach ($n in $a.Cmd) {
                        foreach ($ext in @('.exe', '.cmd', '.bat', '.ps1')) {
                            $f = Join-Path $dd ($n + $ext)
                            if (Test-Path -LiteralPath $f) { $bin = $f; break }
                        }
                        if ($bin) { break }
                    }
                }
            }
            if ($bin) {
                $exe = $bin
                if ($a.Guard) {
                    $gp = R2 $a.Guard $c
                    if (Test-Path -LiteralPath $gp) { $status = '已安装' } else { $status = '待确认' }
                } else {
                    $status = '已安装'
                }
                $ev += "命令 $bin"
                # shim（如 VS Code 内置 copilot shim）的文件版本不可靠，改用包版本
                if ($bin -match '(?i)\\[^\\]*(shim|shims)[^\\]*\\') { $ver = '' }
                else { $ver = Get-FileVer $bin }
                if ($a.VerFile) {
                    $vf = R2 $a.VerFile $c
                    $tv = Get-TextVer $vf
                    if ($tv) { $ver = $tv; $ev += "版本文件 $(Split-Path -Leaf $vf)" }
                }
                if (-not $ver -and $bin -match '(?i)\\[^\\]*(shim|shims)[^\\]*\\') { $ev += '经 shim 调用，版本取自包' }
                if (-not $ver -and $a.Npm) { $ver = Get-NpmPkgVer $a.Npm $c }
                if (-not $ver -and $a.VerCmd) { $ver = Get-ProcVer $bin $a.VerCmd }
            } elseif ($cfgHit) {
                $status = '仅残留配置'
            }
            if ($cfgHit) { $ev += "配置 $cfgHit" }
            if ($ev.Count -eq 0 -and -not $bin) { $ev += '未找到可执行文件与配置目录' }
        }
        elseif ($a.Cat -eq 'Desktop') {
            $best = $null
            foreach ($r in $reg) {
                $nm = [string]$r.DisplayName
                $hit = $false
                foreach ($pat in $a.Reg) { if ($nm -match $pat) { $hit = $true; break } }
                if ($hit -and $a.RegEx -and $nm -match $a.RegEx) { $hit = $false }
                if ($hit) {
                    if (-not $best) { $best = $r }
                    elseif ((CmpNum ([string]$r.DisplayVersion) ([string]$best.DisplayVersion)) -gt 0) { $best = $r }
                }
            }
            if ($best) {
                $status = '已安装'
                $ver = [string]$best.DisplayVersion
                $ev += "注册表 $($best.DisplayName)"
                $dir = ''
                if ($best.InstallLocation) { $dir = ([string]$best.InstallLocation).Trim() }
                elseif ($best.DisplayIcon) {
                    $ic = ([string]$best.DisplayIcon) -replace '"', ''
                    $ic = ($ic -replace ',-?\d+$', '') -replace ',\d+$', ''
                    if ($ic) { try { $dir = Split-Path -Parent $ic } catch { } }
                }
                if ($dir) { $exe = $dir; $ev += "安装目录 $dir" }
            } elseif ($cfgHit) {
                $status = '仅残留配置'
                $ev += "配置 $cfgHit"
            }
            foreach ($pn in $a.Proc) {
                $found = $false
                foreach ($pr in $procList) { if ($pr -eq $pn -or $pr -like "$pn.*") { $found = $true; break } }
                if ($found) { $status = '运行中'; $ev += "进程 $pn"; break }
            }
            # 端口作为运行时证据（桌面应用常内嵌本地服务，如 Ollama 的 11434）
            foreach ($p in $a.Ports) {
                if ($http.ContainsKey([int]$p)) {
                    if ($a.Fp -and ([string]$http[[int]$p]) -match $a.Fp) {
                        if ($status -ne '运行中') { $status = '运行中' }
                        $ev += "端口 $p 指纹匹配"
                    } elseif ($status -eq '已安装') { $status = '运行中（未验证）'; $ev += "端口 $p 开放" }
                    break
                }
            }
            # 没有注册表项时退回命令探测（scoop / winget 安装的桌面应用）
            if (-not $best -and -not $exe) {
                foreach ($n in $a.Cmd) {
                    $s = Get-CmdInfo $n
                    if ($s) {
                        $exe = $s
                        if ($status -eq '未发现') { $status = '已安装' }
                        $ev += "命令 $s"
                        break
                    }
                }
            }
            if (-not $ver -and $exe -and $a.VerCmd) {
                $runExe = $exe
                if (Test-Path -LiteralPath $exe -PathType Container) {
                    $c = Get-ChildItem -LiteralPath $exe -Filter '*.exe' -Force -ErrorAction SilentlyContinue |
                        Where-Object { $_.Name -notmatch '^(unins|update|setup|repair)' } | Select-Object -First 1
                    if ($c) { $runExe = $c.FullName }
                }
                $ver = Get-ProcVer $runExe $a.VerCmd
            }
            if (-not $best -and -not $ev) { $ev += '未找到注册表与配置' }
        }
        else {
            $hitPort = $null
            $hitBody = $null
            foreach ($p in $a.Ports) {
                if ($http.ContainsKey([int]$p)) { $hitPort = [int]$p; $hitBody = $http[[int]$p]; break }
            }
            if ($hitPort) {
                if ($a.Fp -and $hitBody -match $a.Fp) {
                    $status = '运行中'; $ev += "端口 $hitPort 指纹匹配"
                } else {
                    $status = '运行中（未验证）'; $ev += "端口 $hitPort 开放"
                }
            }
            foreach ($n in $a.Cmd) {
                $s = Get-CmdInfo $n
                if ($s) {
                    $exe = $s
                    if ($status -eq '未发现') { $status = '已安装' }
                    $ev += "命令 $s"
                    break
                }
            }
            if ($status -eq '未发现' -and $cfgHit) {
                $status = '仅残留配置'; $ev += "配置 $cfgHit"
            }
            foreach ($pn in $a.Proc) {
                $found = $false
                foreach ($pr in $procList) { if ($pr -eq $pn -or $pr -like "$pn.*") { $found = $true; break } }
                if ($found -and $status -ne '运行中') { $status = '运行中'; $ev += "进程 $pn"; break }
            }
            if (-not $ver -and $exe) { $ver = Get-FileVer $exe }
            if (-not $ver -and $a.Npm) { $ver = Get-NpmPkgVer $a.Npm $c }
            if (-not $ver -and $exe -and $a.VerCmd) { $ver = Get-ProcVer $exe $a.VerCmd }
            if (-not $ver -and $a.VerFile) { $ver = Get-TextVer (R2 $a.VerFile $c) }
            if ($ev.Count -eq 0) { $ev += '未发现端口与进程' }
        }

        $src = ''; $ref = ''
        if ($a.Npm) { $src = 'npm'; $ref = $a.Npm }
        elseif ($a.Pypi) { $src = 'pypi'; $ref = $a.Pypi }
        elseif ($a.Repo) { $src = 'github'; $ref = $a.Repo }
        # 桌面应用：找安装目录里 electron-updater 的更新源（app-update.yml）
        if (-not $src -and $a.Cat -eq 'Desktop' -and $exe) {
            $feed = Get-AppFeed $exe
            if ($feed) { $src = 'feed'; $ref = $feed }
        }

        if (-not $exe -and $cfgHit) { $exe = $cfgHit }

        $o = [pscustomobject]@{
            Id = $a.Id; Name = $a.Name; Vendor = $a.Vendor; Cat = $a.Cat
            Status = $status; Version = $ver; Latest = ''; Newer = $false
            Path = $exe; Evidence = ($ev -join ' · ')
            Src = $src; Ref = $ref; Upd = $a.Upd; UpdHint = $a.UpdHint; UpdCmd = $a.UpdCmd
            CfgPath = $(if ($cfgHit) { $cfgHit } else { '' }); Repo = $a.Repo
        }
        $Sync.Queue.Enqueue(@{ Kind = 'agent'; Data = $o })
    }

    $Sync.Queue.Enqueue(@{ Kind = 'phase'; Data = '正在扫描技能…' })
    $roots = @(
        @{ Root = '~\.claude\skills'; Agent = 'Claude Code' },
        @{ Root = '~\.codex\skills'; Agent = 'Codex' },
        @{ Root = '~\.config\opencode\skills'; Agent = 'OpenCode' },
        @{ Root = '~\.pi\agent\skills'; Agent = 'Pi' },
        @{ Root = '~\.grok\skills'; Agent = 'Grok Build' },
        @{ Root = '~\.kimi-code\skills'; Agent = 'Kimi Code' },
        @{ Root = '~\.hermes\skills'; Agent = 'Hermes' },
        @{ Root = '~\.omp\agent\skills'; Agent = 'Oh My Pi' },
        @{ Root = '~\.agents\skills'; Agent = 'Agents 通用' },
        @{ Root = '~\.continue\skills'; Agent = 'Continue' },
        @{ Root = '~\.cursor\skills'; Agent = 'Cursor' },
        @{ Root = '%LOCALAPPDATA%\hermes\skills'; Agent = 'Hermes' },
        @{ Root = '~\DoubaoWork\skills'; Agent = '豆包工作' },
        @{ Root = '%LOCALAPPDATA%\DoubaoWork\User Data\Default\.doubaowork\agent_mode\workspace\.skills'; Agent = '豆包工作（会话）' }
    )
    $seen = @{}
    foreach ($r in $roots) {
        $p = R2 $r.Root $c
        if (-not (Test-Path -LiteralPath $p)) { continue }
        $files = @()
        try { $files = @(Get-ChildItem -LiteralPath $p -Recurse -Filter 'SKILL.md' -File -Depth 3 -ErrorAction SilentlyContinue) } catch { continue }
        foreach ($f in $files) {
            $key = $f.FullName.ToLowerInvariant()
            if ($seen.ContainsKey($key)) { continue }
            $seen[$key] = $true
            $meta = Read-SkillMeta $f.FullName
            $nm = ''
            if ($meta) { $nm = $meta.Name }
            if (-not $nm) { $nm = Split-Path -Leaf (Split-Path -Parent $f.FullName) }
            $desc = ''
            if ($meta -and $meta.Desc) { $desc = ([string]$meta.Desc) -replace '\s+', ' ' }
            $verTxt = ''
            if ($meta -and $meta.Version) { $verTxt = [string]$meta.Version }
            $Sync.Queue.Enqueue(@{ Kind = 'skill'; Data = [pscustomobject]@{
                Source = $r.Agent; Name = $nm; Version = $verTxt
                Desc = $desc; Path = $f.FullName
            } })
        }
    }

    $Sync.Queue.Enqueue(@{ Kind = 'phase'; Data = '正在读取 MCP 配置…' })
    $mcpCfg = @(
        @{ P = '~\.claude.json'; A = 'Claude Code'; T = 'json'; K = 'mcpServers' },
        @{ P = '~\.claude\settings.json'; A = 'Claude Code'; T = 'json'; K = 'mcpServers' },
        @{ P = '~\.codex\config.toml'; A = 'Codex'; T = 'toml'; K = 'mcp_servers' },
        @{ P = '~\.config\opencode\opencode.json'; A = 'OpenCode'; T = 'json'; K = 'mcp' },
        @{ P = '~\.pi\agent\mcp.json'; A = 'Pi'; T = 'json'; K = 'mcpServers' },
        @{ P = '%APPDATA%\Claude\claude_desktop_config.json'; A = 'Claude 桌面版'; T = 'json'; K = 'mcpServers' },
        @{ P = '~\.cursor\mcp.json'; A = 'Cursor'; T = 'json'; K = 'mcpServers' },
        @{ P = '%APPDATA%\Code\User\mcp.json'; A = 'VS Code'; T = 'json'; K = 'servers' },
        @{ P = '~\.codeium\windsurf\mcp_config.json'; A = 'Windsurf'; T = 'json'; K = 'mcpServers' },
        @{ P = '~\.continue\config.json'; A = 'Continue'; T = 'json'; K = 'mcpServers' },
        @{ P = '~\.gemini\settings.json'; A = 'Gemini CLI'; T = 'json'; K = 'mcpServers' },
        @{ P = '~\.qwen\settings.json'; A = 'Qwen Code'; T = 'json'; K = 'mcpServers' }
    )
    foreach ($cfg in $mcpCfg) {
        $p = R2 $cfg.P $c
        if (-not (Test-Path -LiteralPath $p)) { continue }
        $servers = $null
        if ($cfg.T -eq 'toml') {
            $servers = Read-TomlServers $p
        } else {
            $json = Read-JsonFile $p
            if ($json -and $json.ContainsKey($cfg.K)) { $servers = $json[$cfg.K] }
        }
        if (-not $servers) { continue }
        $names = @()
        if ($servers -is [hashtable]) { $names = @($servers.Keys) }
        else { try { $names = @($servers.PSObject.Properties.Name) } catch { } }
        foreach ($n in $names) {
            $v = $null
            try { $v = $servers[$n] } catch { }
            $type = 'stdio'; $target = ''; $enabled = '是'
            if ($v -is [hashtable]) {
                if ($v.ContainsKey('type') -and $v['type']) { $type = [string]$v['type'] }
                if ($v.ContainsKey('url') -and $v['url']) {
                    if ($type -eq 'stdio') { $type = 'http' }
                    try { $target = ([uri]([string]$v['url']).Trim('"')).Host } catch { $target = '(本地地址)' }
                } elseif ($v.ContainsKey('command') -and $v['command']) {
                    try { $target = Split-Path -Leaf ([string]$v['command']).Trim('"') } catch { $target = [string]$v['command'] }
                }
                if ($v.ContainsKey('enabled') -and ([string]$v['enabled'] -eq 'false' -or $v['enabled'] -eq $false)) { $enabled = '否' }
                if ($v.ContainsKey('disabled') -and ([string]$v['disabled'] -eq 'true' -or $v['disabled'] -eq $true)) { $enabled = '否' }
            }
            $Sync.Queue.Enqueue(@{ Kind = 'mcp'; Data = [pscustomobject]@{
                Source = $cfg.A; Name = [string]$n; Type = $type; Target = $target; Enabled = $enabled; File = $p
            } })
        }
    }

    $Sync.Done = $true
}

function Invoke-VersionCheck {
    param($Sync, $Arg)
    $targets = @($Arg.Targets)
    $cachePath = $Arg.CachePath
    $cache = @{}
    try {
        if (Test-Path -LiteralPath $cachePath) {
            $cache = To-Hash ((Get-Content -LiteralPath $cachePath -Raw) | ConvertFrom-Json)
        }
    } catch { $cache = @{} }
    if (-not $cache) { $cache = @{} }

    foreach ($t in $targets) {
        $latest = ''; $err = ''; $fresh = $false
        $key = "$($t.Src)|$($t.Ref)"
        try {
            $hit = $cache[$key]
            if ($hit -and $hit.at -and $hit.v) {
                $age = ((Get-Date) - [datetime]$hit.at).TotalHours
                if ($age -lt 6) { $latest = [string]$hit.v; $fresh = $true }
            }
        } catch { }
        if (-not $fresh) {
            try {
                if ($t.Src -eq 'npm') {
                    $latest = [string](Invoke-RestMethod -Uri "https://registry.npmjs.org/$($t.Ref)/latest" -TimeoutSec 8 -Headers @{ 'User-Agent' = 'AIAgentScanner/1.0' }).version
                } elseif ($t.Src -eq 'pypi') {
                    $latest = [string](Invoke-RestMethod -Uri "https://pypi.org/pypi/$($t.Ref)/json" -TimeoutSec 8 -Headers @{ 'User-Agent' = 'AIAgentScanner/1.0' }).info.version
                } elseif ($t.Src -eq 'github') {
                    $latest = Get-GithubVer $t.Ref
                } elseif ($t.Src -eq 'feed') {
                    $latest = Get-FeedVer $t.Ref
                }
                # 首选源没拿到时，用条目自带的 GitHub 仓库兜底
                if (-not $latest -and $t.Gh -and $t.Src -ne 'github') { $latest = Get-GithubVer $t.Gh }
            } catch { $err = '查询失败' }
            if (-not $latest -and -not $err) { $err = '查询失败' }
            if ($latest) { $cache[$key] = @{ v = $latest; at = (Get-Date).ToString('s') } }
            Start-Sleep -Milliseconds 150
        }
        $Sync.Queue.Enqueue(@{ Kind = 'ver'; Data = @{ Id = $t.Id; Latest = $latest; Err = $err } })
    }
    try {
        if (-not (Test-Path -LiteralPath (Split-Path -Parent $cachePath))) {
            New-Item -ItemType Directory -Path (Split-Path -Parent $cachePath) -Force | Out-Null
        }
        ($cache | ConvertTo-Json -Depth 4) | Set-Content -LiteralPath $cachePath -Encoding utf8
    } catch { }
    $Sync.Done = $true
}

function Read-Tail([string]$file, $pos) {
    if (-not (Test-Path -LiteralPath $file)) { return '' }
    try {
        $fs = New-Object System.IO.FileStream($file, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try {
            if ($fs.Length -le $pos.Value) { return '' }
            [void]$fs.Seek($pos.Value, [System.IO.SeekOrigin]::Begin)
            $sr = New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8)
            $s = $sr.ReadToEnd()
            $pos.Value = $fs.Position
            return $s
        } finally { $fs.Close() }
    } catch { return '' }
}

function Invoke-Upgrade {
    param($Sync, $Arg)
    $summary = @()
    $total = @($Arg.Items).Count
    $idx = 0
    foreach ($u in $Arg.Items) {
        $idx++
        $Sync.Queue.Enqueue(@{ Kind = 'upgstart'; Data = @{ Index = $idx; Total = $total; Name = $u.Name; Kind = $u.Kind } })
        $ok = $false
        $all = ''
        $errMsg = ''
        $tmpO = Join-Path $env:TEMP ("ais_upg_" + [guid]::NewGuid().ToString('N') + ".out")
        $tmpE = $tmpO + ".err"
        $p = $null
        $posO = 0; $posE = 0
        $bat = ''
        try {
            if ($u.Kind -eq 'npm') {
                # 用临时 .bat 包一层，避免 npm.cmd 路径含空格时的引号问题
                $bat = Join-Path $env:TEMP ("ais_upg_" + [guid]::NewGuid().ToString('N') + ".bat")
                $batTxt = "@echo off`r`nchcp 65001 >nul`r`n`"$($Arg.NpmCmd)`" install -g `"$($u.Pkg)@latest`"`r`n"
                Set-Content -LiteralPath $bat -Value $batTxt -Encoding utf8
                $Sync.Queue.Enqueue(@{ Kind = 'upglog'; Data = @{ Text = "> npm install -g $($u.Pkg)@latest" } })
                $p = Start-Process -FilePath $env:ComSpec -ArgumentList ('/c "' + $bat + '"') -RedirectStandardOutput $tmpO -RedirectStandardError $tmpE -NoNewWindow -PassThru -ErrorAction Stop
            } elseif ($u.Kind -eq 'uv') {
                $Sync.Queue.Enqueue(@{ Kind = 'upglog'; Data = @{ Text = "> uv tool upgrade $($u.Pkg)" } })
                $p = Start-Process -FilePath $Arg.UvCmd -ArgumentList ('tool upgrade ' + $u.Pkg) -RedirectStandardOutput $tmpO -RedirectStandardError $tmpE -NoNewWindow -PassThru -ErrorAction Stop
            } else {
                $errMsg = '该工具不适合自动更新，请按提示手动升级'
            }
        } catch { $errMsg = $_.Exception.Message }

        if ($p) {
            $dead = (Get-Date).AddSeconds(900)
            $halt = $false
            while (-not $p.HasExited) {
                Start-Sleep -Milliseconds 400
                foreach ($pr in @(@($tmpO, 'o'), @($tmpE, 'e'))) {
                    $file = $pr[0]
                    $which = $pr[1]
                    if ($which -eq 'o') { $tail = Read-Tail $file ([ref]$posO) }
                    else { $tail = Read-Tail $file ([ref]$posE) }
                    if ($tail) {
                        $all += $tail
                        foreach ($ln in ($tail -split "`r?`n")) {
                            $t = ([string]$ln).Trim()
                            if (-not $t) { continue }
                            if ($t.Length -gt 260) { $t = $t.Substring(0, 260) + '…' }
                            $Sync.Queue.Enqueue(@{ Kind = 'upglog'; Data = @{ Text = $t } })
                        }
                    }
                }
                if ((Get-Date) -gt $dead) {
                    $halt = $true
                    try { $p.Kill() } catch { }
                    $Sync.Queue.Enqueue(@{ Kind = 'upglog'; Data = @{ Text = '已超过 15 分钟，进程被终止' } })
                    break
                }
            }
            try { [void]$p.WaitForExit(3000) } catch { }
            # 收尾再读一次
            foreach ($pr in @(@($tmpO, 'o'), @($tmpE, 'e'))) {
                if ($pr[1] -eq 'o') { $tail = Read-Tail $pr[0] ([ref]$posO) } else { $tail = Read-Tail $pr[0] ([ref]$posE) }
                if ($tail) {
                    $all += $tail
                    foreach ($ln in ($tail -split "`r?`n")) {
                        $t = ([string]$ln).Trim()
                        if ($t) {
                            if ($t.Length -gt 260) { $t = $t.Substring(0, 260) + '…' }
                            $Sync.Queue.Enqueue(@{ Kind = 'upglog'; Data = @{ Text = $t } })
                        }
                    }
                }
            }
            if (-not $halt) {
                try { $ok = ($p.ExitCode -eq 0) } catch { $ok = $false }
                if (-not $ok) { $errMsg = "退出码 $($p.ExitCode)" }
            } else { $errMsg = '超时终止' }
        }

        foreach ($t in @($tmpO, $tmpE, $bat)) { if ($t) { try { Remove-Item -LiteralPath $t -Force -ErrorAction SilentlyContinue } catch { } } }
        if ($all.Length -gt 3000) { $all = $all.Substring($all.Length - 3000) }
        $summary += [pscustomobject]@{ Name = $u.Name; Ok = $ok; Pkg = $u.Pkg; Out = $all.Trim(); Err = $errMsg }
        $Sync.Queue.Enqueue(@{ Kind = 'upgitemdone'; Data = @{ Index = $idx; Total = $total; Name = $u.Name; Ok = $ok; Err = $errMsg } })
    }
    $Sync.Queue.Enqueue(@{ Kind = 'upgresult'; Data = $summary })
    $Sync.Done = $true
}

try {
    switch ($Arg.Mode) {
        'scan' { Invoke-ScanFull -Sync $Sync -Arg $Arg }
        'version' { Invoke-VersionCheck -Sync $Sync -Arg $Arg }
        'upgrade' { Invoke-Upgrade -Sync $Sync -Arg $Arg }
    }
} catch {
    $Sync.Queue.Enqueue(@{ Kind = 'error'; Data = @{ Message = $_.Exception.Message; Stack = $_.ScriptStackTrace } })
    $Sync.Done = $true
}
'@

# ============================================================
#  UI
# ============================================================
$FN = 'Microsoft YaHei UI'
$Clr = @{
    Bg = '#F5F6F8'; Card = '#FFFFFF'; Border = '#E4E7EC'; Text = '#1D2433'
    Sub = '#7B8494'; Accent = '#2F6BFF'; AccentSoft = '#EEF3FF'
    Green = '#12A150'; Amber = '#C4761A'; Gray = '#98A2B3'; Red = '#D64545'
}
function Cv([string]$hex) { [System.Drawing.ColorTranslator]::FromHtml('#' + $hex.TrimStart('#')) }

$script:F_Base = New-Object System.Drawing.Font $FN, 9
$script:F_Small = New-Object System.Drawing.Font $FN, 8.5
$script:F_Head = New-Object System.Drawing.Font $FN, 9, ([System.Drawing.FontStyle]::Bold)
$script:F_Bold = $script:F_Head
$script:F_Title = New-Object System.Drawing.Font $FN, 15.5, ([System.Drawing.FontStyle]::Bold)
$script:F_Num = New-Object System.Drawing.Font $FN, 15, ([System.Drawing.FontStyle]::Bold)
$script:F_Cap = New-Object System.Drawing.Font $FN, 8.5
$script:F_Nav = New-Object System.Drawing.Font $FN, 9.5

$script:BrWhite = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::White)
$script:BrSub = New-Object System.Drawing.SolidBrush (Cv $Clr.Sub)
$script:BrText = New-Object System.Drawing.SolidBrush (Cv $Clr.Text)
$script:BrGreen = New-Object System.Drawing.SolidBrush (Cv $Clr.Green)
$script:BrAmber = New-Object System.Drawing.SolidBrush (Cv $Clr.Amber)
$script:BrGray = New-Object System.Drawing.SolidBrush (Cv $Clr.Gray)
$script:BrRed = New-Object System.Drawing.SolidBrush (Cv $Clr.Red)
$script:PenBorder = New-Object System.Drawing.Pen (Cv $Clr.Border), 1
$script:SF_L = New-Object System.Drawing.StringFormat
$script:SF_L.Alignment = 'Near'; $script:SF_L.LineAlignment = 'Center'; $script:SF_L.Trimming = 'EllipsisCharacter'; $script:SF_L.FormatFlags = 'NoWrap'

$script:Form = New-Object System.Windows.Forms.Form
$script:Form.Text = 'AI Agent 检测器'
$script:Form.AutoScaleMode = 'None'
$script:Form.Size = New-Object System.Drawing.Size 1180, 780
$script:Form.MinimumSize = New-Object System.Drawing.Size 980, 640
$script:Form.StartPosition = 'CenterScreen'
$script:Form.BackColor = Cv $Clr.Bg
$script:Form.Font = $script:F_Base
$icoFile = Join-Path $ScriptDir 'app.ico'
if (Test-Path $icoFile) { try { $script:Form.Icon = New-Object System.Drawing.Icon $icoFile } catch { } }

$root = New-Object System.Windows.Forms.TableLayoutPanel
$root.Dock = 'Fill'
$root.ColumnCount = 1
$root.RowCount = 5
$root.BackColor = Cv $Clr.Bg
[void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle ([System.Windows.Forms.SizeType]::Absolute, 82)))
[void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle ([System.Windows.Forms.SizeType]::Absolute, 96)))
[void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle ([System.Windows.Forms.SizeType]::Absolute, 48)))
[void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle ([System.Windows.Forms.SizeType]::Percent, 100)))
[void]$root.RowStyles.Add((New-Object System.Windows.Forms.RowStyle ([System.Windows.Forms.SizeType]::Absolute, 54)))
$script:Form.Controls.Add($root)

# ---- 顶栏 ----
$header = New-Object System.Windows.Forms.Panel
$header.Dock = 'Fill'
$header.BackColor = [System.Drawing.Color]::White
$header.Margin = 0
$header.Add_Paint({ param($s, $e) $g = $e.Graphics; $g.DrawLine($script:PenBorder, 0, $s.Height - 1, $s.Width, $s.Height - 1) })
[void]$root.Controls.Add($header, 0, 0)

$lblTitle = New-Object System.Windows.Forms.Label
$lblTitle.Text = 'AI Agent 检测器'
$lblTitle.Font = $script:F_Title
$lblTitle.ForeColor = Cv $Clr.Text
$lblTitle.AutoSize = $false
$lblTitle.Size = New-Object System.Drawing.Size 520, 34
$lblTitle.Location = New-Object System.Drawing.Point 26, 14
$header.Controls.Add($lblTitle)

$lblSub = New-Object System.Windows.Forms.Label
$lblSub.Text = '盘点本机 CLI / 桌面 / WebUI 三类 AI Agent，以及技能与 MCP 服务'
$lblSub.Font = $script:F_Small
$lblSub.ForeColor = Cv $Clr.Sub
$lblSub.AutoSize = $false
$lblSub.Size = New-Object System.Drawing.Size 760, 22
$lblSub.Location = New-Object System.Drawing.Point 28, 50
$header.Controls.Add($lblSub)

function New-Btn([string]$text, [int]$w, [bool]$primary) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $text
    $b.Width = $w; $b.Height = 32
    $b.FlatStyle = 'Flat'
    $b.FlatAppearance.BorderSize = $(if ($primary) { 0 } else { 1 })
    $b.FlatAppearance.BorderColor = Cv $Clr.Border
    $b.BackColor = $(if ($primary) { Cv $Clr.Accent } else { [System.Drawing.Color]::White })
    $b.ForeColor = $(if ($primary) { [System.Drawing.Color]::White } else { Cv $Clr.Text })
    $b.Font = New-Object System.Drawing.Font $FN, 9.5
    $b.Cursor = 'Hand'
    $b.UseVisualStyleBackColor = $false
    $b.FlatAppearance.MouseOverBackColor = $(if ($primary) { Cv '#245BE0' } else { Cv $Clr.AccentSoft })
    $b.FlatAppearance.MouseDownBackColor = $(if ($primary) { Cv '#1E4FC8' } else { Cv '#E3EBFF' })
    $b.Tag = $primary
    return $b
}

$headRight = New-Object System.Windows.Forms.Panel
$headRight.Dock = 'Right'
$headRight.Width = 266
$headRight.BackColor = [System.Drawing.Color]::White
$headRight.Margin = 0
$header.Controls.Add($headRight)

$script:BtnCheck = New-Btn '检查更新' 100 $false
$script:BtnCheck.Location = New-Object System.Drawing.Point 10, 23
$headRight.Controls.Add($script:BtnCheck)

$script:BtnScan = New-Btn '重新扫描' 120 $true
$script:BtnScan.Location = New-Object System.Drawing.Point 122, 23
$headRight.Controls.Add($script:BtnScan)

# ---- 计数卡 ----
$cards = New-Object System.Windows.Forms.TableLayoutPanel
$cards.Dock = 'Fill'
$cards.BackColor = Cv $Clr.Bg
$cards.ColumnCount = 5
$cards.RowCount = 1
$cards.Padding = New-Object System.Windows.Forms.Padding 24, 14, 14, 10
$cards.Margin = 0
for ($ci = 0; $ci -lt 5; $ci++) {
    [void]$cards.ColumnStyles.Add((New-Object System.Windows.Forms.ColumnStyle ([System.Windows.Forms.SizeType]::Percent, 20)))
}
[void]$cards.RowStyles.Add((New-Object System.Windows.Forms.RowStyle ([System.Windows.Forms.SizeType]::Percent, 100)))
[void]$root.Controls.Add($cards, 0, 1)

$script:CardNum = @{}
$script:CardIdx = 0
function New-Card([string]$key, [string]$caption) {
    $p = New-Object System.Windows.Forms.Panel
    $p.Dock = 'Fill'
    $p.BackColor = Cv $Clr.Bg
    $p.Margin = New-Object System.Windows.Forms.Padding 0, 0, 10, 0
    $p.Add_Paint({
        param($s, $e)
        $g = $e.Graphics
        $g.SmoothingMode = 'AntiAlias'
        $path = Get-RoundPath 0.5 0.5 ($s.Width - 1.5) ($s.Height - 1.5) 8
        $g.FillPath($script:BrWhite, $path)
        $g.DrawPath($script:PenBorder, $path)
    })
    $num = New-Object System.Windows.Forms.Label
    $num.Text = '0'
    $num.Font = $script:F_Num
    $num.ForeColor = Cv $Clr.Accent
    $num.AutoSize = $true
    $num.BackColor = [System.Drawing.Color]::Transparent
    $num.Location = New-Object System.Drawing.Point 16, 6
    $p.Controls.Add($num)
    $cap = New-Object System.Windows.Forms.Label
    $cap.Text = $caption
    $cap.Font = $script:F_Cap
    $cap.ForeColor = Cv $Clr.Sub
    $cap.AutoSize = $true
    $cap.BackColor = [System.Drawing.Color]::Transparent
    $cap.Location = New-Object System.Drawing.Point 17, 40
    $cap.AutoEllipsis = $true
    $p.Controls.Add($cap)
    [void]$cards.Controls.Add($p, $script:CardIdx, 0)
    $script:CardIdx++
    $script:CardNum[$key] = $num
}
New-Card 'CLI' 'CLI Agent'
New-Card 'Desktop' '桌面应用'
New-Card 'WebUI' 'WebUI 服务'
New-Card 'Skill' '技能 Skills'
New-Card 'Mcp' 'MCP 服务'

# ---- 导航 + 搜索 ----
$nav = New-Object System.Windows.Forms.Panel
$nav.Dock = 'Fill'
$nav.BackColor = [System.Drawing.Color]::White
$nav.Margin = 0
$nav.Add_Paint({ param($s, $e) $g = $e.Graphics; $g.DrawLine($script:PenBorder, 0, $s.Height - 1, $s.Width, $s.Height - 1) })
[void]$root.Controls.Add($nav, 0, 2)

$script:NavBtns = @{}
$script:NavOrder = @('all', 'CLI', 'Desktop', 'WebUI', 'Skill', 'Mcp')
$navText = @{ all = '全部'; CLI = 'CLI'; Desktop = '桌面'; WebUI = 'WebUI'; Skill = '技能'; Mcp = 'MCP' }
$x = 18
foreach ($k in $script:NavOrder) {
    $b = New-Object System.Windows.Forms.Button
    $b.Text = $navText[$k]
    $b.FlatStyle = 'Flat'
    $b.FlatAppearance.BorderSize = 0
    $b.BackColor = [System.Drawing.Color]::White
    $b.ForeColor = Cv $Clr.Sub
    $b.Font = $script:F_Nav
    $b.Height = 47
    $b.Width = 72
    $b.Location = New-Object System.Drawing.Point $x, 0
    $b.Cursor = 'Hand'
    $b.TextAlign = 'MiddleCenter'
    $b.Tag = $k
    $b.TabStop = $false
    $b.UseVisualStyleBackColor = $false
    $b.FlatAppearance.MouseOverBackColor = [System.Drawing.Color]::White
    $b.FlatAppearance.MouseDownBackColor = [System.Drawing.Color]::White
    $nav.Controls.Add($b)
    $script:NavBtns[$k] = $b
    $script:NavBtns[$k].Add_Click({ param($s, $e) Switch-View ([string]$s.Tag) })
    $x += 72
}
$script:Indicator = New-Object System.Windows.Forms.Panel
$script:Indicator.BackColor = Cv $Clr.Accent
$script:Indicator.Height = 2
$script:Indicator.Width = 72
$script:Indicator.Location = New-Object System.Drawing.Point 18, 46
$nav.Controls.Add($script:Indicator)

$navRight = New-Object System.Windows.Forms.Panel
$navRight.Dock = 'Right'
$navRight.Width = 396
$navRight.BackColor = [System.Drawing.Color]::White
$nav.Controls.Add($navRight)

$searchWrap = New-Object System.Windows.Forms.Panel
$searchWrap.Width = 240; $searchWrap.Height = 30
$searchWrap.BackColor = [System.Drawing.Color]::White
$searchWrap.Location = New-Object System.Drawing.Point 132, 9
$searchWrap.Add_Paint({
    param($s, $e)
    $g = $e.Graphics
    $g.SmoothingMode = 'AntiAlias'
    $path = Get-RoundPath 0.5 0.5 ($s.Width - 1.5) ($s.Height - 1.5) 15
    $g.DrawPath($script:PenBorder, $path)
    $r = New-Object System.Drawing.Rectangle 11, 9, 10, 10
    $g.DrawEllipse($script:BrSub, $r)
    $g.DrawLine($script:BrSub, 20, 18, 25, 23)
})
$navRight.Controls.Add($searchWrap)
$script:TbSearch = New-Object System.Windows.Forms.TextBox
$script:TbSearch.BorderStyle = 'None'
$script:TbSearch.Font = $script:F_Base
$script:TbSearch.ForeColor = Cv $Clr.Text
$script:TbSearch.BackColor = [System.Drawing.Color]::White
$script:TbSearch.Width = 196
$script:TbSearch.Location = New-Object System.Drawing.Point 30, 6
$script:TbSearch.PlaceholderText = '搜索名称 / 路径 / 证据'
$script:TbSearch.Add_TextChanged({ Refill-All })
$searchWrap.Controls.Add($script:TbSearch)

$script:ChkHidden = New-Object System.Windows.Forms.CheckBox
$script:ChkHidden.Text = '显示未发现'
$script:ChkHidden.AutoSize = $true
$script:ChkHidden.Font = $script:F_Small
$script:ChkHidden.ForeColor = Cv $Clr.Sub
$script:ChkHidden.BackColor = [System.Drawing.Color]::White
$script:ChkHidden.Anchor = 'Top,Left'
$script:ChkHidden.Location = New-Object System.Drawing.Point 24, 16
$script:ChkHidden.Add_CheckedChanged({ Refill-All })
$navRight.Controls.Add($script:ChkHidden)

# ---- 内容区 ----
$content = New-Object System.Windows.Forms.Panel
$content.Dock = 'Fill'
$content.BackColor = Cv $Clr.Bg
$content.Padding = New-Object System.Windows.Forms.Padding 24, 0, 24, 14
$content.Margin = 0
[void]$root.Controls.Add($content, 0, 3)

$listWrap = New-Object System.Windows.Forms.Panel
$listWrap.Dock = 'Fill'
$listWrap.BackColor = Cv $Clr.Border
$listWrap.Padding = New-Object System.Windows.Forms.Padding 1
$content.Controls.Add($listWrap)

function New-List([string[]]$cols, [int[]]$w) {
    $lv = New-Object System.Windows.Forms.ListView
    $lv.View = 'Details'
    $lv.FullRowSelect = $true
    $lv.GridLines = $false
    $lv.BorderStyle = 'None'
    $lv.HeaderStyle = 'Nonclickable'
    $lv.MultiSelect = $false
    $lv.HideSelection = $false
    $lv.Font = $script:F_Base
    $lv.BackColor = [System.Drawing.Color]::White
    $lv.Dock = 'Fill'
    $lv.OwnerDraw = $false
    for ($i = 0; $i -lt $cols.Count; $i++) { [void]$lv.Columns.Add($cols[$i], $w[$i]) }
    return $lv
}

$script:LvAgents = New-List @('名称', '类别', '状态', '当前版本', '最新版本', '是否更新', '位置', '证据') @(166, 56, 102, 84, 84, 78, 296, 186)
$script:LvAgents.Tag = 2
$listWrap.Controls.Add($script:LvAgents)

$script:LvSkills = New-List @('来源', '技能名', '版本', '描述', '路径') @(126, 178, 56, 372, 320)
$script:LvSkills.Visible = $false
$script:LvSkills.Font = $script:F_Small
$listWrap.Controls.Add($script:LvSkills)

$script:LvMcp = New-List @('来源', '服务名', '传输', '目标', '启用', '配置文件') @(120, 176, 78, 248, 56, 380)
$script:LvMcp.Visible = $false
$script:LvMcp.Font = $script:F_Small
$listWrap.Controls.Add($script:LvMcp)

# ---- 底栏 ----
$footer = New-Object System.Windows.Forms.Panel
$footer.Dock = 'Fill'
$footer.BackColor = [System.Drawing.Color]::White
$footer.Margin = 0
$footer.Add_Paint({ param($s, $e) $g = $e.Graphics; $g.DrawLine($script:PenBorder, 0, 0, $s.Width, 0) })
[void]$root.Controls.Add($footer, 0, 4)

$script:LblStatus = New-Object System.Windows.Forms.Label
$script:LblStatus.Text = '就绪'
$script:LblStatus.Font = $script:F_Small
$script:LblStatus.ForeColor = Cv $Clr.Sub
$script:LblStatus.AutoSize = $true
$script:LblStatus.Location = New-Object System.Drawing.Point 26, 21
$footer.Controls.Add($script:LblStatus)

$script:BtnJson = New-Btn '导出 JSON' 96 $false
$script:BtnJson.Location = New-Object System.Drawing.Point (1180 - 24 - 96), 11
$script:BtnJson.Anchor = 'Top,Right'
$script:BtnJson.Height = 30
$footer.Controls.Add($script:BtnJson)

$script:BtnCsv = New-Btn '导出 CSV' 92 $false
$script:BtnCsv.Location = New-Object System.Drawing.Point (1180 - 24 - 96 - 8 - 92), 11
$script:BtnCsv.Anchor = 'Top,Right'
$script:BtnCsv.Height = 30
$footer.Controls.Add($script:BtnCsv)

$script:BtnCopy = New-Btn '复制清单' 92 $false
$script:BtnCopy.Location = New-Object System.Drawing.Point (1180 - 24 - 96 - 8 - 92 - 8 - 92), 11
$script:BtnCopy.Anchor = 'Top,Right'
$script:BtnCopy.Height = 30
$footer.Controls.Add($script:BtnCopy)

# ============================================================
#  状态与数据
# ============================================================
$script:Agents = @()
$script:Skills = @()
$script:Mcp = @()
$script:Latest = @{}
$script:ScanText = ''
$script:View = 'all'
$script:Sync = $null
$script:Timer = New-Object System.Windows.Forms.Timer
$script:Timer.Interval = 120
$script:Scanning = $false
$script:UpgForm = $null
$script:UpgItems = @()

function Start-Engine([hashtable]$arg) {
    $syncObj = [hashtable]::Synchronized(@{
        Queue = [System.Collections.Concurrent.ConcurrentQueue[object]]::new()
        Done = $false
    })
    $ps = [powershell]::Create()
    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = 'MTA'
    $rs.Open()
    $ps.Runspace = $rs
    [void]$ps.AddScript($EngineSource).AddArgument($syncObj).AddArgument($arg)
    $h = $ps.BeginInvoke()
    return @{ PS = $ps; RS = $rs; Handle = $h; Sync = $syncObj }
}

function Test-Match([string]$text) {
    $kw = $script:TbSearch.Text.Trim()
    if (-not $kw) { return $true }
    return ($text -like "*$kw*")
}

function Test-AgentShow($a) {
    if (-not $script:ChkHidden.Checked -and $a.Status -eq '未发现') { return $false }
    return (Test-Match "$($a.Name) $($a.Path) $($a.Evidence)")
}

function Fill-Agents {
    $script:LvAgents.BeginUpdate()
    $script:LvAgents.Items.Clear()
    foreach ($a in $script:Agents) {
        if ($script:View -ne 'all' -and $script:View -ne 'Skill' -and $script:View -ne 'Mcp' -and $a.Cat -ne $script:View) { continue }
        if ($script:View -in 'Skill', 'Mcp') { continue }
        if (-not (Test-AgentShow $a)) { continue }
        [void]$script:LvAgents.Items.Add((New-AgentItem $a))
    }
    $script:LvAgents.EndUpdate()
    if ($script:LvAgents.Items.Count -gt 0) { try { $script:LvAgents.TopItem = $script:LvAgents.Items[0] } catch { } }
}

function Get-UpdState($a) {
    $r = @{ Latest = ''; Show = ''; State = '—'; Actionable = $false; How = ''; Kind = ''; Pkg = ''; Tip = ''; Cmd = '' }
    $info = $null
    if ($script:Latest.ContainsKey($a.Id)) { $info = $script:Latest[$a.Id] }
    if ($info -and [string]$info.Latest) {
        $r.Latest = [string]$info.Latest
    } else {
        if (-not $a.Src) {
            if ($a.Cat -eq 'Desktop') {
                $r.Show = '应用内'
                $r.Tip = "「$($a.Name)」没有公开的版本接口，只能在应用里点「检查更新」看是否有新版（当前 $($a.Version)）"
            } else {
                $r.Tip = '无发布源，需用官方安装包或自带更新器'
            }
        } elseif ($info -and $info.Err) {
            $r.Tip = '查询未返回版本（网络或发布源异常，可稍后重试）'
        } else {
            $r.Tip = '查询未返回版本（网络或发布源异常，可稍后重试）'
        }
        return $r
    }
    $cur = [string]$a.Version
    if (-not $cur) { $r.State = '?'; $r.Tip = '当前版本读不到，无法自动比对' }
    else {
        $cmp = Compare-Ver $cur $r.Latest
        if ($cmp -eq $null) { $r.State = $(if ($cur -eq $r.Latest) { '否' } else { '?' }) }
        elseif ($cmp -lt 0) {
            if ($a.Upd -eq 'npm' -or $a.Upd -eq 'uv') { $r.State = '是'; $r.Actionable = $true }
            else { $r.State = '是(手动)' }
        } else { $r.State = '否' }
    }
    if ($a.Upd -eq 'npm') { $r.How = "npm i -g $($a.Ref)@latest"; $r.Kind = 'npm'; $r.Pkg = $a.Ref }
    elseif ($a.Upd -eq 'uv') { $r.How = "uv tool upgrade $($a.Ref)"; $r.Kind = 'uv'; $r.Pkg = $a.Ref }
    elseif ($a.PSObject.Properties['UpdCmd'] -and $a.UpdCmd) { $r.How = "在终端执行：$($a.UpdCmd)"; $r.Cmd = [string]$a.UpdCmd }
    elseif ($a.UpdHint) { $r.How = $a.UpdHint }
    elseif ($a.Cat -eq 'Desktop') { $r.How = "$($a.Name) 有 $($r.Latest) 可用，请在应用内点「检查更新 / 立即更新」完成（桌面应用由它自己的安装器接管，本工具不代跑）" }
    else { $r.How = '官方安装包 / 应用内更新' }
    if ($r.State -eq '是(手动)') { $r.Tip = $r.How }
    return $r
}

function New-AgentItem($a) {
    $catTxt = $a.Cat
    if ($a.Cat -eq 'Desktop') { $catTxt = '桌面' }
    $it = New-Object System.Windows.Forms.ListViewItem ([string]$a.Name)
    $it.UseItemStyleForSubItems = $false
    [void]$it.SubItems.Add([string]$catTxt)
    $st = [string]$a.Status
    if ($st -eq '未发现') { $dot = ''; $stColor = Cv $Clr.Gray }
    elseif ($st -like '运行中*') { $dot = '● '; $stColor = Cv $Clr.Green }
    elseif ($st -eq '已安装') { $dot = '● '; $stColor = Cv $Clr.Text }
    elseif ($st -like '待确认*') { $dot = '● '; $stColor = Cv $Clr.Amber }
    elseif ($st -eq '仅残留配置') { $dot = '● '; $stColor = Cv $Clr.Amber }
    else { $dot = '○ '; $stColor = Cv $Clr.Gray }
    $si = $it.SubItems.Add($dot + $st)
    $si.ForeColor = $stColor
    $si.Text = $dot + $st
    $vi = $it.SubItems.Add([string]$a.Version)
    $vi.ForeColor = $(if ($a.Version) { Cv $Clr.Text } else { Cv $Clr.Gray })

    $u = Get-UpdState $a
    $ltxt = '—'
    if ($u.Latest) { $ltxt = $u.Latest } elseif ($u.Show) { $ltxt = $u.Show }
    $lt = $it.SubItems.Add($ltxt)
    $lt.ForeColor = $(if ($u.Latest) { Cv $Clr.Text } else { Cv $Clr.Gray })

    $ut = $it.SubItems.Add($u.State)
    if ($u.State -eq '是') { $ut.ForeColor = Cv $Clr.Amber; $ut.Font = $script:F_Bold }
    elseif ($u.State -eq '是(手动)') { $ut.ForeColor = Cv $Clr.Amber }
    elseif ($u.State -eq '否') { $ut.ForeColor = Cv $Clr.Green }
    else { $ut.ForeColor = Cv $Clr.Gray }

    $pi = $it.SubItems.Add([string]$a.Path)
    $pi.ForeColor = Cv $Clr.Sub
    $ei = $it.SubItems.Add([string]$a.Evidence)
    $ei.ForeColor = Cv $Clr.Sub
    $it.Tag = $a
    return $it
}

function Fill-Skills {
    $script:LvSkills.BeginUpdate()
    $script:LvSkills.Items.Clear()
    foreach ($s in $script:Skills) {
        if (-not (Test-Match "$($s.Name) $($s.Source) $($s.Path)")) { continue }
        $it = New-Object System.Windows.Forms.ListViewItem ([string]$s.Source)
        [void]$it.SubItems.Add([string]$s.Name)
        [void]$it.SubItems.Add([string]$s.Version)
        [void]$it.SubItems.Add([string]$s.Desc)
        [void]$it.SubItems.Add([string]$s.Path)
        $it.Tag = $s
        [void]$script:LvSkills.Items.Add($it)
    }
    $script:LvSkills.EndUpdate()
    if ($script:LvSkills.Items.Count -gt 0) { try { $script:LvSkills.TopItem = $script:LvSkills.Items[0] } catch { } }
}

function Fill-Mcp {
    $script:LvMcp.BeginUpdate()
    $script:LvMcp.Items.Clear()
    foreach ($m in $script:Mcp) {
        if (-not (Test-Match "$($m.Name) $($m.Source) $($m.File)")) { continue }
        $it = New-Object System.Windows.Forms.ListViewItem ([string]$m.Source)
        [void]$it.SubItems.Add([string]$m.Name)
        [void]$it.SubItems.Add([string]$m.Type)
        [void]$it.SubItems.Add([string]$m.Target)
        [void]$it.SubItems.Add([string]$m.Enabled)
        [void]$it.SubItems.Add([string]$m.File)
        $it.Tag = $m
        [void]$script:LvMcp.Items.Add($it)
    }
    $script:LvMcp.EndUpdate()
    if ($script:LvMcp.Items.Count -gt 0) { try { $script:LvMcp.TopItem = $script:LvMcp.Items[0] } catch { } }
}

function Refill-All {
    Fill-Agents
    Fill-Skills
    Fill-Mcp
}

function Update-Cards {
    $script:CardNum['CLI'].Text = [string](@($script:Agents | Where-Object { $_.Cat -eq 'CLI' -and $_.Status -ne '未发现' })).Count
    $script:CardNum['Desktop'].Text = [string](@($script:Agents | Where-Object { $_.Cat -eq 'Desktop' -and $_.Status -ne '未发现' })).Count
    $script:CardNum['WebUI'].Text = [string](@($script:Agents | Where-Object { $_.Cat -eq 'WebUI' -and $_.Status -ne '未发现' })).Count
    $script:CardNum['Skill'].Text = [string]$script:Skills.Count
    $script:CardNum['Mcp'].Text = [string]$script:Mcp.Count
}

function Switch-View([string]$v) {
    $script:View = $v
    foreach ($k in $script:NavOrder) {
        $b = $script:NavBtns[$k]
        if ($k -eq $v) {
            $b.ForeColor = Cv $Clr.Accent
            $b.Font = New-Object System.Drawing.Font $FN, 9.5, ([System.Drawing.FontStyle]::Bold)
            $script:Indicator.Location = New-Object System.Drawing.Point $b.Location.X, 46
        } else {
            $b.ForeColor = Cv $Clr.Sub
            $b.Font = $script:F_Nav
        }
    }
    $isAgent = ($v -in 'all', 'CLI', 'Desktop', 'WebUI')
    $script:LvAgents.Visible = $isAgent
    $script:LvSkills.Visible = ($v -eq 'Skill')
    $script:LvMcp.Visible = ($v -eq 'Mcp')
    Refill-All
    try {
        if ($script:LvAgents.Visible) { $script:LvAgents.Focus() }
        elseif ($script:LvSkills.Visible) { $script:LvSkills.Focus() }
        else { $script:LvMcp.Focus() }
    } catch { }
}

function Reset-Data {
    $script:Agents = @()
    $script:Skills = @()
    $script:Mcp = @()
    $script:Latest = @{}
    $script:LvAgents.Items.Clear()
    $script:LvSkills.Items.Clear()
    $script:LvMcp.Items.Clear()
    foreach ($k in @('CLI', 'Desktop', 'WebUI', 'Skill', 'Mcp')) { $script:CardNum[$k].Text = '0' }
}

function Start-Scan {
    Reset-Data
    $ctx = @{
        UserProfile = $env:USERPROFILE
        AppData = $env:APPDATA
        LocalAppData = $env:LOCALAPPDATA
        ProgramFiles = $env:ProgramFiles
    }
    $script:Sync = Start-Engine @{ Mode = 'scan'; Ctx = $ctx }
    $script:Scanning = $true
    $script:LblStatus.Text = '正在扫描…'
    $script:BtnScan.Enabled = $false
    $script:BtnCheck.Enabled = $false
    $script:Timer.Start()
}

$script:Timer.Add_Tick({
    if (-not $script:Sync) { return }
    $item = $null
    $n = 0
    while ($n -lt 80 -and $script:Sync.Sync.Queue.TryDequeue([ref]$item)) {
        $n++
        $k = $item.Kind
        if ($k -eq 'agent') {
            $script:Agents += $item.Data
            $a = $item.Data
            if ($script:View -in 'all', 'CLI', 'Desktop', 'WebUI') {
                if (($script:View -eq 'all' -or $a.Cat -eq $script:View) -and (Test-AgentShow $a)) {
                    [void]$script:LvAgents.Items.Add((New-AgentItem $a))
                }
            }
        } elseif ($k -eq 'skill') {
            $script:Skills += $item.Data
            if ($script:View -eq 'Skill') {
                $s = $item.Data
                if (Test-Match "$($s.Name) $($s.Source) $($s.Path)") {
                    $it = New-Object System.Windows.Forms.ListViewItem ([string]$s.Source)
                    [void]$it.SubItems.Add([string]$s.Name)
                    [void]$it.SubItems.Add([string]$s.Version)
                    [void]$it.SubItems.Add([string]$s.Desc)
                    [void]$it.SubItems.Add([string]$s.Path)
                    $it.Tag = $s
                    [void]$script:LvSkills.Items.Add($it)
                }
            }
        } elseif ($k -eq 'mcp') {
            $script:Mcp += $item.Data
            if ($script:View -eq 'Mcp') {
                $m = $item.Data
                if (Test-Match "$($m.Name) $($m.Source) $($m.File)") {
                    $it = New-Object System.Windows.Forms.ListViewItem ([string]$m.Source)
                    [void]$it.SubItems.Add([string]$m.Name)
                    [void]$it.SubItems.Add([string]$m.Type)
                    [void]$it.SubItems.Add([string]$m.Target)
                    [void]$it.SubItems.Add([string]$m.Enabled)
                    [void]$it.SubItems.Add([string]$m.File)
                    $it.Tag = $m
                    [void]$script:LvMcp.Items.Add($it)
                }
            }
        } elseif ($k -eq 'phase') {
            $script:LblStatus.Text = [string]$item.Data
        } elseif ($k -eq 'ver') {
            $script:Latest[$item.Data.Id] = $item.Data
        } elseif ($k -eq 'upgstart') {
            $script:UpgIndex = [int]$item.Data.Index
            $script:UpgTotal = [int]$item.Data.Total
            $script:UpgCur = [string]$item.Data.Name
            Add-UpgLog ("—— 开始：$($item.Data.Name)（$($item.Data.Index)/$($item.Data.Total)）")
            Update-UpgUi
        } elseif ($k -eq 'upglog') {
            Add-UpgLog ([string]$item.Data.Text)
            $script:UpgLastOut = Get-Date
        } elseif ($k -eq 'upgitemdone') {
            $okTxt = '成功'; if (-not $item.Data.Ok) { $okTxt = '失败' }
            Add-UpgLog ("—— 结束：$($item.Data.Name) $okTxt $($item.Data.Err)")
            if ($item.Data.Ok) { $script:UpgDoneCount++ }
            Update-UpgUi
        } elseif ($k -eq 'upg') {
            Add-UpgLog ([string]$item.Data.Text)
        } elseif ($k -eq 'upgresult') {
            $script:UpgItems = $item.Data
            $script:UpgFinished = $true
        } elseif ($k -eq 'error') {
            $script:LblStatus.Text = '扫描出错：' + [string]$item.Data.Message
            Write-Log ("扫描错误: " + $item.Data.Message + " @ " + $item.Data.Stack)
        }
    }
    Update-Cards
    if ($script:Sync.Sync.Done -and $script:Sync.Sync.Queue.Count -eq 0) {
        $script:Timer.Stop()
        try { $script:Sync.PS.Dispose() } catch { }
        try { $script:Sync.RS.Dispose() } catch { }
        $script:Sync = $null
        $script:BtnScan.Enabled = $true
        $script:BtnCheck.Enabled = $true
        $wasScan = $script:Scanning
        $wasCheck = $script:Checking
        $script:Scanning = $false
        $script:Checking = $false
        if ($wasScan) {
            $count = @($script:Agents | Where-Object { $_.Status -ne '未发现' }).Count
            $script:ScanText = "扫描完成 · 发现 $count 个 Agent · $($script:Skills.Count) 个技能 · $($script:Mcp.Count) 个 MCP"
            $script:LblStatus.Text = $script:ScanText
        }
        if ($wasCheck) {
            $script:CheckWatch = $true
            [void]$script:Form.BeginInvoke([Action] { Complete-Check })
        }
        Refill-All
        Update-Cards
        # 扫描完成后自动补一次版本查询（静默，不弹窗），让「最新版本 / 是否更新」列直接有值
        if ($wasScan -and $script:AutoVersion) { Start-Check -silent }
    }
})

$script:BtnScan.Add_Click({ Start-Scan })
$script:BtnCheck.Add_Click({ Start-Check })

function Start-Check {
    param([switch]$Silent)
    $targets = @()
    foreach ($a in $script:Agents) {
        if ($a.Status -eq '未发现' -or $a.Status -eq '仅残留配置') { continue }
        if (-not $a.Src -or -not $a.Ref) { continue }
        $cur = [string]$a.Version
        $gh = ''
        if ($a.PSObject.Properties['Repo']) { $gh = [string]$a.Repo }
        $targets += @{ Id = $a.Id; Name = $a.Name; Current = $cur; Src = $a.Src; Ref = $a.Ref; Gh = $gh }
    }
    if ($targets.Count -eq 0) {
        if (-not $Silent) { [System.Windows.Forms.MessageBox]::Show('没有可查询更新源的项目。', '检查更新', 'OK', 'Information') | Out-Null }
        return
    }
    if (-not (Test-Path $CacheDir)) { New-Item -ItemType Directory -Path $CacheDir -Force | Out-Null }
    $script:CheckSilent = [bool]$Silent
    $script:Sync = Start-Engine @{ Mode = 'version'; Targets = $targets; CachePath = (Join-Path $CacheDir 'versions.json') }
    $script:Checking = $true
    $script:LblStatus.Text = "正在检查 $($targets.Count) 个项目的线上版本…"
    $script:BtnCheck.Enabled = $false
    $script:BtnScan.Enabled = $false
    $script:Timer.Start()
}

# 初值：启动后扫描完成即自动查询版本
$script:AutoVersion = $true
$script:CheckSilent = $false

# ============================================================
#  版本比较与升级
# ============================================================
function Compare-Ver([string]$a, [string]$b) {
    $na = @(); $nb = @()
    foreach ($m in [regex]::Matches($a, '\d+')) { $na += [int]$m.Value }
    foreach ($m in [regex]::Matches($b, '\d+')) { $nb += [int]$m.Value }
    if ($na.Count -eq 0 -or $nb.Count -eq 0) { return $null }
    $len = [Math]::Max($na.Count, $nb.Count)
    for ($i = 0; $i -lt $len; $i++) {
        $x = 0; $y = 0
        if ($i -lt $na.Count) { $x = $na[$i] }
        if ($i -lt $nb.Count) { $y = $nb[$i] }
        if ($x -lt $y) { return -1 }
        if ($x -gt $y) { return 1 }
    }
    return 0
}

function Show-UpdateDialog($items) {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = '发现可用更新'
    $dlg.Size = New-Object System.Drawing.Size 620, 420
    $dlg.StartPosition = 'CenterParent'
    $dlg.BackColor = [System.Drawing.Color]::White
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.Font = $script:F_Base
    $dlg.TopMost = $true

    $h = New-Object System.Windows.Forms.Label
    $autoN = @($items | Where-Object { $_.Actionable }).Count
    $h.Text = "以下 $($items.Count) 项有新版本（$autoN 项可一键更新，$($items.Count - $autoN) 项需手动）"
    $h.Font = New-Object System.Drawing.Font $FN, 10, ([System.Drawing.FontStyle]::Bold)
    $h.AutoSize = $true
    $h.Location = New-Object System.Drawing.Point 22, 18
    $dlg.Controls.Add($h)

    $tip = New-Object System.Windows.Forms.Label
    $tip.Text = '勾选项由本工具代跑 npm / uv；[手动] 项只给升级方式提示。'
    $tip.Font = $script:F_Small
    $tip.ForeColor = Cv $Clr.Sub
    $tip.AutoSize = $false
    $tip.Size = New-Object System.Drawing.Size 566, 20
    $tip.Location = New-Object System.Drawing.Point 22, 48
    $dlg.Controls.Add($tip)

    $clb = New-Object System.Windows.Forms.CheckedListBox
    $clb.Location = New-Object System.Drawing.Point 22, 82
    $clb.Size = New-Object System.Drawing.Size 566, 250
    $clb.CheckOnClick = $true
    $clb.BorderStyle = 'FixedSingle'
    $clb.Font = $script:F_Base
    $clb.HorizontalScrollbar = $true
    foreach ($u in $items) {
        $checked = ($u.Actionable -eq $true)
        $tag = '[手动]'
        if ($u.Actionable) { $tag = '[可自动]' }
        [void]$clb.Items.Add("$tag  $($u.Name)    $($u.Current)  →  $($u.Latest)", $checked)
    }
    $dlg.Controls.Add($clb)

    $ok = New-Object System.Windows.Forms.Button
    $ok.Text = '更新选中'
    $ok.DialogResult = 'OK'
    $ok.Width = 96; $ok.Height = 30
    $ok.Location = New-Object System.Drawing.Point (620 - 22 - 96 - 10 - 96), 344
    $ok.FlatStyle = 'Flat'
    $ok.BackColor = Cv $Clr.Accent
    $ok.ForeColor = [System.Drawing.Color]::White
    $ok.FlatAppearance.BorderSize = 0
    $dlg.Controls.Add($ok)

    $cancel = New-Object System.Windows.Forms.Button
    $cancel.Text = '关闭'
    $cancel.DialogResult = 'Cancel'
    $cancel.Width = 96; $cancel.Height = 30
    $cancel.Location = New-Object System.Drawing.Point (620 - 22 - 96), 344
    $cancel.FlatStyle = 'Flat'
    $dlg.Controls.Add($cancel)
    $dlg.AcceptButton = $ok
    $dlg.CancelButton = $cancel

    $res = $dlg.ShowDialog($script:Form)
    if ($res -ne 'OK') { $dlg.Dispose(); return $null }
    $sel = @()
    for ($i = 0; $i -lt $clb.Items.Count; $i++) {
        if ($clb.GetItemChecked($i)) {
            $u = $items[$i]
            if ($u.Actionable) { $sel += $u }
        }
    }
    $dlg.Dispose()
    if ($sel.Count -eq 0) {
        $manual = @($items | Where-Object { -not $_.Actionable })
        $lines = @()
        foreach ($m in $manual) { $lines += "$($m.Name) → $($m.Latest)    $($m.How)" }
        $msgTxt = '没有选中可自动更新的项目。'
        if ($lines.Count -gt 0) { $msgTxt += "`n`n以下需手动升级：`n" + ($lines -join "`n") }
        [System.Windows.Forms.MessageBox]::Show($msgTxt, '更新提示', 'OK', 'Information') | Out-Null
        return $null
    }
    return $sel
}

function Add-UpgLog([string]$line) {
    $t = ([string]$line).TrimEnd()
    if (-not $t) { return }
    $script:UpgLogLines += $t
    if ($script:UpgLogLines.Count -gt 700) {
        $script:UpgLogLines = @($script:UpgLogLines | Select-Object -Last 700)
    }
    if (-not $script:UpgForm -or $script:UpgForm.IsDisposed) { return }
    $tb = $script:UpgForm.Controls['upglog']
    if (-not $tb) { return }
    $tb.Text = ($script:UpgLogLines -join "`r`n")
    try { $tb.SelectionStart = $tb.Text.Length; $tb.ScrollToCaret() } catch { }
}

function Update-UpgUi {
    if (-not $script:UpgForm -or $script:UpgForm.IsDisposed) { return }
    $f = $script:UpgForm
    $total = [Math]::Max(1, [int]$script:UpgTotal)
    $done = [Math]::Max(0, [int]$script:UpgDoneCount)
    $pct = [int](($done / $total) * 100)
    if ($pct -gt 100) { $pct = 100 }
    try { $f.Controls['upgtotal'].Value = $pct } catch { }
    try { $f.Controls['upgpct'].Text = "总进度  $done / $total 项（$pct%）" } catch { }

    $cur = [string]$script:UpgCur
    if ($script:UpgFinished) {
        try { $f.Controls['upgsub'].Text = '全部完成' } catch { }
        try { $f.Controls['upgcur'].Style = 'Blocks'; $f.Controls['upgcur'].Value = 100 } catch { }
    } elseif ($cur) {
        $i = [Math]::Min([int]$script:UpgIndex, $total)
        try { $f.Controls['upgsub'].Text = "当前：$cur（第 $i / $total 项）" } catch { }
    }

    $el = [int]((Get-Date) - $script:UpgStart).TotalSeconds
    $idle = [int]((Get-Date) - $script:UpgLastOut).TotalSeconds
    try {
        $f.Controls['upgclock'].Text = "已用时 $([TimeSpan]::FromSeconds($el).ToString('mm\:ss')) · 最近输出 $idle 秒前"
    } catch { }

    $hint = $f.Controls['upghint']
    if ($hint) {
        if ($script:UpgFinished) {
            $hint.Text = '更新已结束，正在重新扫描…'
            $hint.ForeColor = Cv $Clr.Green
        } elseif ($idle -ge 90) {
            $hint.Text = "已 $idle 秒没有新输出，很可能卡在网络请求。可继续等待；若超过 3 分钟建议点「停止更新」，然后手动在终端执行上方命令查看真实报错。"
            $hint.ForeColor = Cv $Clr.Red
        } elseif ($idle -ge 30) {
            $hint.Text = "$idle 秒没有新输出，正在等待下载/编译，属正常现象，请看上方日志确认。"
            $hint.ForeColor = Cv $Clr.Amber
        } else {
            $hint.Text = 'npm 会在解包与链接二进制时静默一段时间，下方日志有新增即表示仍在工作。'
            $hint.ForeColor = Cv $Clr.Sub
        }
    }
}

function Start-Upgrade($sel) {
    $sel = @($sel)
    if ($sel.Count -eq 0) { return }
    $cmds = @()
    foreach ($u in $sel) { $cmds += "$($u.Name)  ←  $($u.Cmd)" }
    $ask = "将执行以下 $($sel.Count) 条命令：`n`n" + ($cmds -join "`n") + "`n`n更新在后台运行，窗口可随时最小化或关闭查看详情。"
    $r = [System.Windows.Forms.MessageBox]::Show($ask, '确认升级', 'YesNo', 'Warning')
    if ($r -ne 'Yes') { return }

    $npmCmd = Join-Path $env:ProgramFiles 'nodejs\npm.cmd'
    if (-not (Test-Path $npmCmd)) {
        $g = Get-Command npm.cmd -ErrorAction SilentlyContinue
        if ($g) { $npmCmd = $g.Source } else { $npmCmd = 'npm.cmd' }
    }
    $uvCmd = Join-Path $env:USERPROFILE '.local\bin\uv.exe'
    if (-not (Test-Path $uvCmd)) {
        $g = Get-Command uv -ErrorAction SilentlyContinue
        if ($g) { $uvCmd = $g.Source } else { $uvCmd = 'uv' }
    }

    $items = @()
    foreach ($u in $sel) { $items += @{ Name = $u.Name; Kind = $u.Kind; Pkg = $u.Pkg } }

    $f = New-Object System.Windows.Forms.Form
    $f.Text = '正在更新'
    $f.ClientSize = New-Object System.Drawing.Size 600, 470
    $f.StartPosition = 'CenterParent'
    $f.FormBorderStyle = 'FixedSingle'
    $f.MaximizeBox = $false; $f.MinimizeBox = $true
    $f.BackColor = [System.Drawing.Color]::White
    $f.AutoScaleMode = 'None'
    $f.TopMost = $false

    $h = New-Object System.Windows.Forms.Label
    $h.Name = 'upghdr'; $h.Text = '正在更新 AI Agent'
    $h.AutoSize = $false
    $h.Location = New-Object System.Drawing.Point 22, 16
    $h.Size = New-Object System.Drawing.Size 400, 26
    $h.Font = New-Object System.Drawing.Font $FN, 12, ([System.Drawing.FontStyle]::Bold)
    $h.ForeColor = Cv $Clr.Text
    $f.Controls.Add($h)

    $s1 = New-Object System.Windows.Forms.Label
    $s1.Name = 'upgsub'; $s1.Text = '准备中…'
    $s1.AutoSize = $false
    $s1.Location = New-Object System.Drawing.Point 22, 44
    $s1.Size = New-Object System.Drawing.Size 556, 20
    $s1.Font = $script:F_Base
    $s1.ForeColor = Cv $Clr.Sub
    $f.Controls.Add($s1)

    $p1 = New-Object System.Windows.Forms.Label
    $p1.Name = 'upgpct'; $p1.Text = "总进度  0 / $($items.Count) 项（0%）"
    $p1.AutoSize = $false
    $p1.Location = New-Object System.Drawing.Point 22, 68
    $p1.Size = New-Object System.Drawing.Size 556, 18
    $p1.Font = $script:F_Small
    $p1.ForeColor = Cv $Clr.Text
    $f.Controls.Add($p1)

    $pb = New-Object System.Windows.Forms.ProgressBar
    $pb.Name = 'upgtotal'
    $pb.Style = 'Continuous'
    $pb.Minimum = 0; $pb.Maximum = 100; $pb.Value = 0
    $pb.Location = New-Object System.Drawing.Point 22, 88
    $pb.Size = New-Object System.Drawing.Size 556, 14
    $f.Controls.Add($pb)

    $cb = New-Object System.Windows.Forms.ProgressBar
    $cb.Name = 'upgcur'
    $cb.Style = 'Marquee'
    $cb.MarqueeAnimationSpeed = 25
    $cb.Location = New-Object System.Drawing.Point 22, 106
    $cb.Size = New-Object System.Drawing.Size 556, 6
    $f.Controls.Add($cb)

    $clock = New-Object System.Windows.Forms.Label
    $clock.Name = 'upgclock'; $clock.Text = '已用时 00:00 · 最近输出 0 秒前'
    $clock.AutoSize = $false
    $clock.Location = New-Object System.Drawing.Point 22, 116
    $clock.Size = New-Object System.Drawing.Size 556, 18
    $clock.Font = $script:F_Small
    $clock.ForeColor = Cv $Clr.Sub
    $f.Controls.Add($clock)

    $lh = New-Object System.Windows.Forms.Label
    $lh.Name = 'upgloghdr'; $lh.Text = '更新详情'
    $lh.AutoSize = $false
    $lh.Location = New-Object System.Drawing.Point 22, 138
    $lh.Size = New-Object System.Drawing.Size 200, 18
    $lh.Font = $script:F_Small
    $lh.ForeColor = Cv $Clr.Sub
    $f.Controls.Add($lh)

    $tb = New-Object System.Windows.Forms.TextBox
    $tb.Name = 'upglog'
    $tb.Multiline = $true
    $tb.ReadOnly = $true
    $tb.ScrollBars = 'Vertical'
    $tb.BorderStyle = 'FixedSingle'
    $tb.WordWrap = $true
    $tb.BackColor = [System.Drawing.Color]::FromArgb(250, 251, 252)
    $tb.ForeColor = Cv $Clr.Text
    $tb.Font = New-Object System.Drawing.Font $FN, 8.5
    $tb.Location = New-Object System.Drawing.Point 22, 158
    $tb.Size = New-Object System.Drawing.Size 556, 190
    $tb.Text = ''
    $f.Controls.Add($tb)

    $hint = New-Object System.Windows.Forms.Label
    $hint.Name = 'upghint'; $hint.Text = 'npm 解包时会静默一段时间，日志有新增表示仍在工作。'
    $hint.AutoSize = $false
    $hint.Location = New-Object System.Drawing.Point 22, 354
    $hint.Size = New-Object System.Drawing.Size 556, 40
    $hint.Font = $script:F_Small
    $hint.ForeColor = Cv $Clr.Sub
    $f.Controls.Add($hint)

    $btnBack = New-Btn '后台继续' 104 $false
    $btnBack.Location = New-Object System.Drawing.Point 366, 406
    $btnBack.Height = 30
    $btnBack.Add_Click({
        if ($script:UpgForm -and -not $script:UpgForm.IsDisposed) { $script:UpgForm.Hide() }
        $script:LblStatus.Text = '更新在后台进行（完成后会自动提示）'
    })
    $f.Controls.Add($btnBack)

    $btnStop = New-Btn '停止更新' 104 $false
    $btnStop.Location = New-Object System.Drawing.Point 474, 406
    $btnStop.Height = 30
    $btnStop.Add_Click({
        $r = [System.Windows.Forms.MessageBox]::Show('停止会中断当前安装，可能留下未完成的包；确定停止？', '停止更新', 'YesNo', 'Warning')
        if ($r -ne 'Yes') { return }
        try { if ($script:Sync -and $script:Sync.PS) { $script:Sync.PS.Stop() } } catch { }
        $script:UpgStopped = $true
        $script:UpgFinished = $true
    })
    $f.Controls.Add($btnStop)

    $script:UpgForm = $f
    $script:UpgLogLines = @()
    $script:UpgIndex = 0
    $script:UpgTotal = $items.Count
    $script:UpgCur = ''
    $script:UpgDoneCount = 0
    $script:UpgFinished = $false
    $script:UpgStopped = $false
    $script:UpgStart = Get-Date
    $script:UpgLastOut = Get-Date
    $f.Show($script:Form)

    $script:Sync = Start-Engine @{ Mode = 'upgrade'; Items = $items; NpmCmd = $npmCmd; UvCmd = $uvCmd }
    $script:Timer.Start()
    $script:UpgradeWatch = $true
    Update-UpgUi
}

# 升级进度刷新与收尾（独立计时器，不再依赖 $script:Sync 是否被置空）
$script:UpgTimer = New-Object System.Windows.Forms.Timer
$script:UpgTimer.Interval = 300
$script:UpgTimer.Add_Tick({
    if (-not $script:UpgradeWatch) { return }
    if (-not $script:UpgFinished) { Update-UpgUi; return }

    $script:UpgradeWatch = $false
    $script:UpgTimer.Stop()
    if ($script:UpgForm -and -not $script:UpgForm.IsDisposed) { $script:UpgForm.Hide() }

    $ok = @($script:UpgItems | Where-Object { $_.Ok }).Count
    $bad = @($script:UpgItems | Where-Object { -not $_.Ok }).Count
    $lines = @()
    foreach ($r in $script:UpgItems) {
        $st = '成功'; if (-not $r.Ok) { $st = '失败' }
        $lines += "[$st] $($r.Name)$(if ($r.Err) { ' — ' + $r.Err } else { '' })"
    }
    try { ($script:UpgItems | ConvertTo-Json -Depth 5) | Set-Content -Path (Join-Path $ScriptDir 'update.log') -Encoding utf8 } catch { }
    if ($script:UpgForm -and -not $script:UpgForm.IsDisposed) { $script:UpgForm.Close() }

    if ($script:UpgStopped) {
        $script:LblStatus.Text = '更新已中止'
        [System.Windows.Forms.MessageBox]::Show("更新已中止。已完成的项可能已生效，建议重新扫描确认。`n`n详情见：`nupdate.log", '更新中止', 'OK', 'Warning') | Out-Null
        Start-Scan
        return
    }
    $cost = [int]((Get-Date) - $script:UpgStart).TotalSeconds
    $msg = "更新结束：$ok 成功 / $bad 失败（用时 $cost 秒）`n`n" + ($lines -join "`n")
    if ($bad -gt 0) {
        $msg += "`n`n失败项可点「后台继续」→查看详情，或手动在终端执行确认报错。完整日志：update.log"
    }
    $msg += "`n`n关闭后将自动重新扫描。"
    [System.Windows.Forms.MessageBox]::Show($msg, '更新结果', 'OK', $(if ($bad -gt 0) { 'Warning' } else { 'Information' })) | Out-Null
    Start-Scan
})
$script:UpgTimer.Start()

# 检查更新完成后的处理（由主计时器在 Done 时调用）
$script:CheckWatch = $false
function Complete-Check {
    if (-not $script:CheckWatch) { return }
    $script:CheckWatch = $false

    $items = @()
    foreach ($a in $script:Agents) {
        if ($a.Status -eq '未发现') { continue }
        $u = Get-UpdState $a
        if ($u.State -ne '是' -and $u.State -ne '是(手动)') { continue }
        if ($u.State -eq '是') {
            $a.Newer = $true
            if ($script:Latest.ContainsKey($a.Id)) { $script:Latest[$a.Id].Newer = $true }
        }
        $cmd = '（不代执行）'
        if ($u.Kind -eq 'npm') { $cmd = "npm i -g $($u.Pkg)@latest" }
        elseif ($u.Kind -eq 'uv') { $cmd = "uv tool upgrade $($u.Pkg)" }
        $items += [pscustomobject]@{
            Name = $a.Name; Current = $a.Version; Latest = $u.Latest
            Actionable = $u.Actionable; How = $u.How; Kind = $u.Kind; Pkg = $u.Pkg; Cmd = $cmd
            Agent = $a
        }
    }
    Refill-All
    $autoN = @($items | Where-Object { $_.Actionable }).Count

    if ($script:CheckSilent) {
        $script:CheckSilent = $false
        $base = [string]$script:ScanText
        if (-not $base) { $base = '扫描完成' }
        $script:LblStatus.Text = "$base ｜ 版本已同步：$($items.Count) 项有新版（$autoN 项可一键更新）"
        return
    }
    $script:LblStatus.Text = "版本检查完成 · $($items.Count) 项有新版本（$autoN 项可一键更新）"

    if ($items.Count -eq 0) {
        [System.Windows.Forms.MessageBox]::Show("已检测的 $($script:Latest.Count) 个发布源均无新版本，或当前版本已是最新。", '检查更新', 'OK', 'Information') | Out-Null
        return
    }
    $sel = Show-UpdateDialog $items
    if ($sel -and $sel.Count -gt 0) { Start-Upgrade $sel }
}

# ============================================================
#  导出 / 复制 / 打开
# ============================================================
function Get-CurrentRows {
    $lv = $script:LvAgents
    if ($script:View -eq 'Skill') { $lv = $script:LvSkills }
    elseif ($script:View -eq 'Mcp') { $lv = $script:LvMcp }
    $rows = @()
    foreach ($it in $lv.Items) {
        $o = [ordered]@{}
        for ($i = 0; $i -lt $lv.Columns.Count; $i++) { $o[$lv.Columns[$i].Text] = $it.SubItems[$i].Text }
        $rows += ([pscustomobject]$o)
    }
    return $rows
}

$script:BtnCsv.Add_Click({
    $rows = @(Get-CurrentRows)
    if ($rows.Count -eq 0) { return }
    $sfd = New-Object System.Windows.Forms.SaveFileDialog
    $sfd.Filter = 'CSV 文件 (*.csv)|*.csv'
    $sfd.FileName = "ai-agents-$(Get-Date -Format 'yyyyMMdd-HHmm').csv"
    if ($sfd.ShowDialog() -eq 'OK') {
        $rows | Export-Csv -Path $sfd.FileName -NoTypeInformation -Encoding utf8BOM
        $script:LblStatus.Text = "已导出：$($sfd.FileName)"
    }
})

$script:BtnJson.Add_Click({
    $obj = [ordered]@{
        generatedAt = (Get-Date).ToString('s')
        computer = $env:COMPUTERNAME
        agents = $script:Agents
        skills = $script:Skills
        mcp = $script:Mcp
    }
    $sfd = New-Object System.Windows.Forms.SaveFileDialog
    $sfd.Filter = 'JSON 文件 (*.json)|*.json'
    $sfd.FileName = "ai-agents-$(Get-Date -Format 'yyyyMMdd-HHmm').json"
    if ($sfd.ShowDialog() -eq 'OK') {
        $obj | ConvertTo-Json -Depth 6 | Set-Content -Path $sfd.FileName -Encoding utf8
        $script:LblStatus.Text = "已导出：$($sfd.FileName)"
    }
})

$script:BtnCopy.Add_Click({
    $rows = @(Get-CurrentRows)
    if ($rows.Count -eq 0) { return }
    $txt = ($rows | ForEach-Object { ($_.PSObject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" }) -join ' | ' }) -join "`n"
    [System.Windows.Forms.Clipboard]::SetText($txt)
    $script:LblStatus.Text = "已复制 $($rows.Count) 行到剪贴板"
})

function New-UpgItem($a) {
    $u = Get-UpdState $a
    $cmd = '（不代执行）'
    if ($u.Kind -eq 'npm') { $cmd = "npm i -g $($u.Pkg)@latest" }
    elseif ($u.Kind -eq 'uv') { $cmd = "uv tool upgrade $($u.Pkg)" }
    return [pscustomobject]@{
        Name = $a.Name; Current = $a.Version; Latest = $u.Latest
        Actionable = $u.Actionable; How = $u.How; Kind = $u.Kind; Pkg = $u.Pkg; Cmd = $cmd; Agent = $a
    }
}

function Update-One($a) {
    $u = Get-UpdState $a
    if ($u.State -eq '是') {
        $one = @(New-UpgItem $a)
        Start-Upgrade $one
    } elseif ($u.State -eq '是(手动)') {
        if ($u.Cmd) { Show-CliGuide $a $u; return }
        if ($a.Cat -eq 'Desktop') {
            $r = [System.Windows.Forms.MessageBox]::Show("$($a.Name)：$($a.Version) → $($u.Latest)`n`n桌面应用要它自己在应用内更新（本工具不代跑安装器）。`n要现在打开它，让你在应用里点「检查更新」吗？", '有新版可用', 'YesNo', 'Information')
            if ($r -eq 'Yes') { Open-AppExe $a }
            return
        }
        if ($u.Cmd -or $a.Npm -or $a.Pypi) { Show-CliGuide $a $u; return }
        [System.Windows.Forms.MessageBox]::Show("$($a.Name)：$($a.Version) → $($u.Latest)`n`n这一项不由本工具代跑，请按下面的方式升级：`n$($u.How)", '需手动升级', 'OK', 'Information') | Out-Null
    } elseif ($u.State -eq '否') {
        [System.Windows.Forms.MessageBox]::Show("$($a.Name) 已经是最新版本（$($u.Latest)）。", '无需更新', 'OK', 'Information') | Out-Null
    } elseif ($u.State -eq '—' -and $u.Show -eq '应用内') {
        $r = [System.Windows.Forms.MessageBox]::Show("$($a.Name) 没有公开的版本接口，正常只能在应用内检查更新。`n当前版本：$($a.Version)`n`n要现在打开它吗？", '版本信息', 'YesNo', 'Information')
        if ($r -eq 'Yes') { Open-AppExe $a }
    } else {
        [System.Windows.Forms.MessageBox]::Show("$($a.Name) 没有可比对的最新版本信息。`n`n$($u.Tip)", '版本信息', 'OK', 'Information') | Out-Null
    }
}

function Show-CliGuide($a, $u) {
    $cmd = ''
    if ($u.Cmd) { $cmd = [string]$u.Cmd }
    elseif ($a.Npm) { $cmd = "npm i -g $($a.Npm)@latest" }
    elseif ($a.Pypi) { $cmd = "uv tool upgrade $($a.Pypi)" }
    if (-not $cmd) { return }

    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = '终端升级指引'
    $dlg.Size = New-Object System.Drawing.Size 660, 360
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.BackColor = [System.Drawing.Color]::White
    $dlg.Font = $script:F_Base
    $dlg.TopMost = $true

    $h = New-Object System.Windows.Forms.Label
    $h.Text = "在终端里升级 $($a.Name)"
    $h.Font = New-Object System.Drawing.Font $FN, 11, ([System.Drawing.FontStyle]::Bold)
    $h.AutoSize = $false
    $h.Size = New-Object System.Drawing.Size 596, 28
    $h.Location = New-Object System.Drawing.Point 22, 18
    $dlg.Controls.Add($h)

    $sub = New-Object System.Windows.Forms.Label
    $sub.Text = "当前 $($a.Version)  →  最新 $($u.Latest)"
    $sub.Font = $script:F_Small
    $sub.ForeColor = Cv $Clr.Accent
    $sub.AutoSize = $false
    $sub.Size = New-Object System.Drawing.Size 596, 20
    $sub.Location = New-Object System.Drawing.Point 22, 48
    $dlg.Controls.Add($sub)

    $steps = New-Object System.Windows.Forms.Label
    $steps.Text = ("1. 按 Win+X 选「终端」，或按 Win+R 输入 cmd 后回车；`r`n2. 把下面这条命令粘贴进去、回车执行；`r`n3. 跑完回到本工具，点右上角「重新扫描」核对版本是否变了。")
    $steps.Font = $script:F_Small
    $steps.ForeColor = Cv $Clr.Sub
    $steps.AutoSize = $false
    $steps.Size = New-Object System.Drawing.Size 596, 64
    $steps.Location = New-Object System.Drawing.Point 22, 74
    $dlg.Controls.Add($steps)

    $tb = New-Object System.Windows.Forms.TextBox
    $tb.Text = $cmd
    $tb.ReadOnly = $true
    $tb.BorderStyle = 'FixedSingle'
    $tb.Font = New-Object System.Drawing.Font 'Consolas', 10
    $tb.Location = New-Object System.Drawing.Point 22, 146
    $tb.Size = New-Object System.Drawing.Size 596, 28
    $tb.BackColor = Cv $Clr.Card
    $dlg.Controls.Add($tb)

    $note = New-Object System.Windows.Forms.Label
    $txt = '命令只更新这一项，不会影响其它工具。'
    if ($a.UpdHint) { $txt = [string]$a.UpdHint }
    $note.Text = $txt
    $note.Font = $script:F_Small
    $note.ForeColor = Cv $Clr.Sub
    $note.AutoSize = $false
    $note.Size = New-Object System.Drawing.Size 596, 52
    $note.Location = New-Object System.Drawing.Point 22, 182
    $dlg.Controls.Add($note)

    $b1 = New-Btn '复制命令' 100 $true
    $b1.Location = New-Object System.Drawing.Point (660 - 22 - 100 - 8 - 100 - 8 - 100), 268
    $b1.DialogResult = 'OK'
    $dlg.Controls.Add($b1)

    $b2 = New-Btn '打开终端' 100 $false
    $b2.Location = New-Object System.Drawing.Point (660 - 22 - 100 - 8 - 100), 268
    $b2.DialogResult = 'Yes'
    $dlg.Controls.Add($b2)

    $b3 = New-Btn '关闭' 100 $false
    $b3.Location = New-Object System.Drawing.Point (660 - 22 - 100), 268
    $b3.DialogResult = 'Cancel'
    $dlg.Controls.Add($b3)
    $dlg.CancelButton = $b3

    $res = $dlg.ShowDialog($script:Form)
    $dlg.Dispose()
    try { [System.Windows.Forms.Clipboard]::SetText($cmd) } catch { }
    if ($res -eq 'OK') {
        $script:LblStatus.Text = "已复制升级命令：$cmd"
        return
    }
    if ($res -eq 'Yes') {
        try {
            $wt = Get-Command wt.exe -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($wt) { Start-Process -FilePath $wt.Source -ArgumentList '-d', $env:USERPROFILE }
            else { Start-Process -FilePath "$env:ComSpec" -ArgumentList '/k', "cd /d `"$env:USERPROFILE`"" }
            $script:LblStatus.Text = "已复制命令并打开终端，按 Ctrl+V 粘贴后回车即可"
        } catch {
            $script:LblStatus.Text = "打开终端失败，请手动打开终端后粘贴命令"
        }
    }
}

function Open-AppExe($a) {
    $p = [string]$a.Path
    if (-not $p -or -not (Test-Path -LiteralPath $p)) { return }
    try {
        if (Test-Path -LiteralPath $p -PathType Container) {
            $cand = Get-ChildItem -LiteralPath $p -Filter '*.exe' -Force -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -notmatch '^(unins|update|setup|repair)' } |
                Sort-Object { if ($_.BaseName -eq ([string]$a.Name)) { 0 } else { 1 } }, Length -Descending |
                Select-Object -First 1
            if ($cand) { Start-Process -FilePath $cand.FullName } else { Start-Process explorer.exe -ArgumentList "`"$p`"" }
        } else { Start-Process -FilePath $p }
    } catch {
        [System.Windows.Forms.MessageBox]::Show("打不开应用：$($_.Exception.Message)`n路径：$p", '打开应用', 'OK', 'Warning') | Out-Null
    }
}

# 用 Shell 的删除接口（能进回收站、全程静默不弹系统错误框），返回错误码
if (-not ('AisShellDel' -as [type])) {
    Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
[StructLayout(LayoutKind.Sequential, CharSet=CharSet.Unicode)]
public struct SHFileOpW {
  public IntPtr hwnd; public uint wFunc; public string pFrom; public string pTo;
  public ushort fFlags; public bool fAnyOperationsAborted; public IntPtr hNameMappings; public string lpszProgressTitle;
}
public class AisShellDel {
  [DllImport("shell32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
  static extern int SHFileOperation(ref SHFileOpW op);
  public static int Delete(string path, bool recycle) {
    SHFileOpW op = new SHFileOpW();
    op.wFunc = 3;                    // FO_DELETE
    op.pFrom = path + "\u0000\u0000"; // 双 null 结尾的列表
    op.pTo = null;
    ushort f = (ushort)(0x10 | 0x04 | 0x400); // NOCONFIRMATION | SILENT | NOERRORUI
    if (recycle) f = (ushort)(f | 0x40);      // ALLOWUNDO 进回收站
    op.fFlags = f;
    int r = SHFileOperation(ref op);
    if (op.fAnyOperationsAborted) { return 1223; }
    return r;
  }
}
'@
}

function Remove-Residual($a) {
    if ([string]$a.Status -ne '仅残留配置') { return }
    $p = ''
    if ($a.PSObject.Properties['CfgPath']) { $p = [string]$a.CfgPath }
    if (-not $p) { $p = [string]$a.Path }
    if (-not $p -or -not (Test-Path -LiteralPath $p)) {
        [System.Windows.Forms.MessageBox]::Show("没有找到残留目录（可能已被删除），重新扫描即可。", '删除残留配置', 'OK', 'Information') | Out-Null
        return
    }
    $isDir = Test-Path -LiteralPath $p -PathType Container
    $kindTxt = '目录'; if (-not $isDir) { $kindTxt = '文件' }
    $r = [System.Windows.Forms.MessageBox]::Show("将把下面这个残留$kindTxt移入回收站（可从回收站恢复）：`n`n$p`n`n$($a.Name) 目前只找到配置、没找到主程序，删除后它会从列表里消失。确定删除？", '删除残留配置', 'YesNo', 'Warning')
    if ($r -ne 'Yes') { return }

    while ($true) {
        $code = -1
        try { $code = [AisShellDel]::Delete($p, $true) } catch { $code = -2 }
        if ($code -eq 0) {
            Write-Log "已删除残留配置（回收站）: $p"
            $script:LblStatus.Text = "已把残留配置移入回收站：$($a.Name)"
            Start-Scan
            return
        }
        # 第二次：不进回收站，直接删（有些目录不允许进回收站）
        $code2 = -1
        try { $code2 = [AisShellDel]::Delete($p, $false) } catch { $code2 = -2 }
        if ($code2 -eq 0) {
            Write-Log "已删除残留配置（直接删除）: $p"
            $script:LblStatus.Text = "已删除残留配置：$($a.Name)（未能进回收站）"
            Start-Scan
            return
        }
        $act = Show-DelFailDialog $a $p $code $code2
        if ($act -ne 'retry') { return }
        if (-not (Test-Path -LiteralPath $p)) {
            $script:LblStatus.Text = "残留配置已不存在：$($a.Name)"
            Start-Scan
            return
        }
    }
}

function Get-DelReason([int]$code) {
    switch ($code) {
        5 { return '拒绝访问（权限不足，或被安全软件/系统保护拦截）' }
        32 { return '文件被占用（有程序正打开它）' }
        124 { return '拒绝访问（源被保护，常见于安全软件的勒索/隐私防护）' }
        2 { return '路径不存在' }
        3 { return '路径不存在' }
        1223 { return '操作被取消' }
        -2 { return '调用删除接口失败' }
        default { return "删除失败（错误码 $code）" }
    }
}

function Show-DelFailDialog($a, [string]$p, [int]$code, [int]$code2) {
    $dlg = New-Object System.Windows.Forms.Form
    $dlg.Text = '删不掉这个残留'
    $dlg.Size = New-Object System.Drawing.Size 640, 430
    $dlg.StartPosition = 'CenterParent'
    $dlg.FormBorderStyle = 'FixedDialog'
    $dlg.MaximizeBox = $false
    $dlg.MinimizeBox = $false
    $dlg.BackColor = [System.Drawing.Color]::White
    $dlg.Font = $script:F_Base
    $dlg.TopMost = $true

    $t = New-Object System.Windows.Forms.Label
    $t.Text = "「$($a.Name)」的配置目录没能删掉"
    $t.Font = New-Object System.Drawing.Font $FN, 11, ([System.Drawing.FontStyle]::Bold)
    $t.AutoSize = $false
    $t.Size = New-Object System.Drawing.Size 596, 28
    $t.Location = New-Object System.Drawing.Point 22, 18
    $dlg.Controls.Add($t)

    $why = Get-DelReason $code
    $why2 = Get-DelReason $code2
    $av = @()
    try { $av = @(Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -ErrorAction SilentlyContinue | ForEach-Object { $_.displayName } | Where-Object { $_ -notmatch 'Defender' }) } catch { }
    $tips = @(
        "第一次（移入回收站）：$why",
        "第二次（直接删除）：$why2",
        '',
        '可以按下面的顺序处理：',
        '1. 先在托盘/任务栏完全退出相关程序（例如豆包工作、opencode 终端、编辑器），再点“再试一次”；',
        '2. 权限不足时，右键本工具的快捷方式“以管理员身份运行”后再删；'
    )
    if ($av.Count -gt 0) { $tips += "3. 检测到 $(($av -join ' / '))，若开了「勒索防护 / 隐私保护」，把该目录加信任或临时关闭防护后再删；" }
    else { $tips += '3. 若装了安全软件，检查它的“勒索防护/隐私保护”是否拦了这个目录；' }
    $tips += '4. 也可以在资源管理器里手动删除（路径见下），实在删不掉重启电脑后再删。'

    $body = New-Object System.Windows.Forms.Label
    $body.Text = ($tips -join "`r`n")
    $body.AutoSize = $false
    $body.Size = New-Object System.Drawing.Size 596, 210
    $body.Location = New-Object System.Drawing.Point 22, 52
    $body.Font = $script:F_Small
    $body.ForeColor = Cv $Clr.Sub
    $dlg.Controls.Add($body)

    $tb = New-Object System.Windows.Forms.TextBox
    $tb.Text = $p
    $tb.ReadOnly = $true
    $tb.BorderStyle = 'FixedSingle'
    $tb.Location = New-Object System.Drawing.Point 22, 272
    $tb.Size = New-Object System.Drawing.Size 596, 26
    $tb.Font = $script:F_Small
    $dlg.Controls.Add($tb)

    $note = New-Object System.Windows.Forms.Label
    $note.Text = '提示：路径可直接选中复制，粘贴到资源管理器里手动删除。'
    $note.AutoSize = $false
    $note.Size = New-Object System.Drawing.Size 596, 20
    $note.Location = New-Object System.Drawing.Point 22, 304
    $note.Font = $script:F_Small
    $note.ForeColor = Cv $Clr.Gray
    $dlg.Controls.Add($note)

    $btnRetry = New-Btn '再试一次' 100 $true
    $btnRetry.Location = New-Object System.Drawing.Point (640 - 22 - 100 - 8 - 100 - 8 - 100), 350
    $btnRetry.DialogResult = 'OK'
    $dlg.Controls.Add($btnRetry)

    $btnCopy = New-Btn '复制路径' 100 $false
    $btnCopy.Location = New-Object System.Drawing.Point (640 - 22 - 100 - 8 - 100), 350
    $btnCopy.DialogResult = 'Yes'
    $dlg.Controls.Add($btnCopy)

    $btnClose = New-Btn '关闭' 100 $false
    $btnClose.Location = New-Object System.Drawing.Point (640 - 22 - 100), 350
    $btnClose.DialogResult = 'Cancel'
    $dlg.Controls.Add($btnClose)
    $dlg.CancelButton = $btnClose

    $res = $dlg.ShowDialog($script:Form)
    $dlg.Dispose()
    if ($res -eq 'Yes') {
        try { [System.Windows.Forms.Clipboard]::SetText($p) } catch { }
        $script:LblStatus.Text = "已复制路径：$p"
        return 'close'
    }
    if ($res -eq 'OK') { return 'retry' }
    return 'close'
}

# 右键菜单
$script:MenuAgent = New-Object System.Windows.Forms.ContextMenuStrip
$miUpd = New-Object System.Windows.Forms.ToolStripMenuItem '更新这一项'
$miUpd.Add_Click({ $it = $script:LvAgents.SelectedItems; if ($it.Count) { Update-One $it[0].Tag } })
$script:MenuAgent.Items.Add($miUpd)
$miDel = New-Object System.Windows.Forms.ToolStripMenuItem '删除残留配置（移入回收站）'
$miDel.Add_Click({ $it = $script:LvAgents.SelectedItems; if ($it.Count) { Remove-Residual $it[0].Tag } })
$script:MenuAgent.Items.Add($miDel)
$miOpen = New-Object System.Windows.Forms.ToolStripMenuItem '打开所在目录'
$miOpen.Add_Click({
    $it = $script:LvAgents.SelectedItems
    if (-not $it.Count) { return }
    $p = [string]$it[0].Tag.Path
    if (-not $p) { if ($it[0].Tag.PSObject.Properties['CfgPath']) { $p = [string]$it[0].Tag.CfgPath } }
    if ($p -and (Test-Path -LiteralPath $p)) { Start-Process explorer.exe -ArgumentList "/select,`"$p`"" }
})
$script:MenuAgent.Items.Add($miOpen)
$miCopy = New-Object System.Windows.Forms.ToolStripMenuItem '复制这一行的证据'
$miCopy.Add_Click({
    $it = $script:LvAgents.SelectedItems
    if ($it.Count) {
        $a = $it[0].Tag
        [System.Windows.Forms.Clipboard]::SetText("$($a.Name) | $($a.Status) | 当前 $($a.Version) | 位置 $($a.Path) | $($a.Evidence)")
    }
})
$script:MenuAgent.Items.Add($miCopy)
$script:LvAgents.ContextMenuStrip = $script:MenuAgent
$script:LvAgents.Add_MouseDown({
    param($s, $e)
    if ($e.Button -eq 'Right') {
        $hit = $s.GetItemAt($e.X, $e.Y)
        if ($hit) { $hit.Selected = $true }
        $a = $null
        if ($s.SelectedItems.Count) { $a = $s.SelectedItems[0].Tag }
        $u = $null
        if ($a) { $u = Get-UpdState $a }
        $en = $false
        if ($a -and ([string]$a.Status -eq '仅残留配置')) { $en = $true }
        $script:MenuAgent.Items[1].Enabled = $en
        $txt = '更新这一项'
        if ($u -and $u.State -eq '否') { $txt = '更新这一项（已是最新）' }
        elseif ($u -and $u.State -eq '是(手动)') { $txt = '如何手动更新…' }
        elseif ($u -and $u.State -eq '—') { $txt = '更新这一项（无发布源）' }
        $script:MenuAgent.Items[0].Text = $txt
    }
})

foreach ($lv in @($script:LvSkills, $script:LvMcp)) {
    $lv.Add_MouseDoubleClick({
        param($s, $e)
        if ($s.SelectedItems.Count -eq 0) { return }
        $tag = $s.SelectedItems[0].Tag
        $p = ''
        if ($tag -and $tag.PSObject.Properties['Path']) { $p = [string]$tag.Path }
        elseif ($tag -and $tag.PSObject.Properties['File']) { $p = [string]$tag.File }
        if ($p -and (Test-Path -LiteralPath $p)) {
            Start-Process explorer.exe -ArgumentList "/select,`"$p`""
        }
    })
}

if (-not ('AisLvHit' -as [type])) {
    Add-Type -TypeDefinition @'
using System; using System.Runtime.InteropServices;
public class AisLvHit {
  [DllImport("user32.dll", CharSet = CharSet.Auto)]
  public static extern IntPtr SendMessage(IntPtr hWnd, int msg, IntPtr wParam, ref HITINFO lParam);
  public struct HITINFO { public int X; public int Y; public int Item; public int SubItem; }
  public static int Sub(IntPtr h, int x, int y) {
    HITINFO hi = new HITINFO(); hi.X = x; hi.Y = y;
    SendMessage(h, 0x1039, IntPtr.Zero, ref hi);
    return hi.SubItem;
  }
}
'@
}
function Get-SubIdx($lv, [int]$x, [int]$y) {
    try {
        $i = [AisLvHit]::Sub($lv.Handle, $x, $y)
        if ($i -ge 0) { return $i }
    } catch { }
    # 回退：按列宽累加估算
    $acc = 0
    for ($k = 0; $k -lt $lv.Columns.Count; $k++) {
        $acc += $lv.Columns[$k].Width
        if ($x -le $acc) { return $k }
    }
    return -1
}

$script:LvAgents.Add_MouseClick({
    param($s, $e)
    if ($e.Button -ne 'Left') { return }
    $hit = $s.GetItemAt($e.X, $e.Y)
    if (-not $hit) { return }
    # 只有点在「是否更新」这一列（索引 5）才触发更新
    $idx = Get-SubIdx $s $e.X $e.Y
    if ($idx -ne 5) { return }
    $a = $hit.Tag
    if (-not $a) { return }
    $u = Get-UpdState $a
    if ($u.State -eq '是' -or $u.State -eq '是(手动)' -or ($u.State -eq '—' -and $u.Show -eq '应用内')) { Update-One $a }
    elseif ($u.State -eq '?' -or $u.State -eq '—') { $script:LblStatus.Text = "$($a.Name)：$($u.Tip)" }
})

$script:LvAgents.Add_MouseDoubleClick({
    param($s, $e)
    if ($s.SelectedItems.Count -eq 0) { return }
    $a = $s.SelectedItems[0].Tag
    if (-not $a) { return }
    $u = Get-UpdState $a
    if ($u.State -eq '是' -or $u.State -eq '是(手动)') { Update-One $a; return }
    $p = [string]$a.Path
    if ($p -and (Test-Path -LiteralPath $p)) { Start-Process explorer.exe -ArgumentList "/select,`"$p`"" }
})

$script:LvAgents.Add_SelectedIndexChanged({
    $it = $script:LvAgents.SelectedItems
    if ($it.Count -eq 0 -or -not $it[0].Tag) { return }
    $sel = $it[0].Tag
    if ([string]$sel.Status -eq '仅残留配置') {
        $script:LblStatus.Text = "「$($sel.Name)」只剩配置目录 · 右键可「删除残留配置（移入回收站）」"
    }
})

# ============================================================
#  启动
# ============================================================
$script:Form.Add_Shown({
    Switch-View 'all'
    Start-Scan
})

$script:Form.Add_FormClosing({
    try { if ($script:Sync -and $script:Sync.PS) { $script:Sync.PS.Stop() } } catch { }
})

try {
    [System.Windows.Forms.Application]::Run($script:Form)
} catch {
    Write-Log ("UI 异常: " + $_.Exception.Message + " @ " + $_.ScriptStackTrace)
    [System.Windows.Forms.MessageBox]::Show("启动失败：$($_.Exception.Message)`n详见 $LogPath", 'AI Agent 检测器', 'OK', 'Error') | Out-Null
}


