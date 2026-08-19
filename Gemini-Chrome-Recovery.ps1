#requires -Version 5.1

[CmdletBinding()]
param(
    [ValidateSet('Menu', 'Status', 'Repair', 'Undo', 'EmergencyRestore', 'SelfTest')]
    [string]$Action = 'Menu',

    [string]$ChromeUserDataPath = '',

    [string]$Confirmation = ''
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

try {
    [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
} catch {
    # Console encoding is best-effort only.
}

if ([string]::IsNullOrWhiteSpace($ChromeUserDataPath)) {
    $ChromeUserDataPath = Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data'
}

$script:TargetCountry = 'us'
$script:LastExitCode = 0
$script:EligiblePattern = '(?<prefix>"is_glic_eligible"\s*:\s*)(?<value>true|false)'
$script:CountryPattern = '(?<prefix>"variations_country"\s*:\s*")(?<value>[^"]*)(?<suffix>")'
$script:PermanentCountryPattern = '(?<prefix>"variations_permanent_consistency_country"\s*:\s*\[\s*"[^"]*"\s*,\s*")(?<value>[^"]*)(?<suffix>"\s*\])'

function Get-ToolPaths {
    param([Parameter(Mandatory = $true)][string]$UserDataPath)

    return [pscustomobject]@{
        UserData   = $UserDataPath
        LocalState = Join-Path $UserDataPath 'Local State'
        Backup     = Join-Path $UserDataPath 'Local State.bak'
    }
}

function Read-TextFile {
    param([Parameter(Mandatory = $true)][string]$Path)

    return [System.IO.File]::ReadAllText($Path, [System.Text.Encoding]::UTF8)
}

function Test-JsonText {
    param([Parameter(Mandatory = $true)][string]$Text)

    try {
        $null = ConvertFrom-Json -InputObject $Text -ErrorAction Stop
        return $true
    } catch {
        return $false
    }
}

function Get-GlicDetails {
    param([Parameter(Mandatory = $true)][string]$Text)

    $eligibleMatches = [regex]::Matches($Text, $script:EligiblePattern)
    $countryMatches = [regex]::Matches($Text, $script:CountryPattern)
    $permanentMatches = [regex]::Matches($Text, $script:PermanentCountryPattern)

    return [pscustomobject]@{
        EligibleCount          = $eligibleMatches.Count
        EligibleValues         = @($eligibleMatches | ForEach-Object { $_.Groups['value'].Value.ToLowerInvariant() })
        CountryCount           = $countryMatches.Count
        CountryValues          = @($countryMatches | ForEach-Object { $_.Groups['value'].Value.ToLowerInvariant() })
        PermanentCountryCount  = $permanentMatches.Count
        PermanentCountryValues = @($permanentMatches | ForEach-Object { $_.Groups['value'].Value.ToLowerInvariant() })
    }
}

function Assert-RequiredFields {
    param([Parameter(Mandatory = $true)]$Details)

    $missing = @()
    if ($Details.EligibleCount -lt 1) { $missing += 'is_glic_eligible' }
    if ($Details.CountryCount -lt 1) { $missing += 'variations_country' }
    if ($Details.PermanentCountryCount -lt 1) { $missing += 'variations_permanent_consistency_country' }

    if ($missing.Count -gt 0) {
        throw ('缺少必要字段：' + ($missing -join ', ') + '。为避免写错位置，工具未作修改。')
    }
}

function Test-AllValuesEqual {
    param(
        [Parameter(Mandatory = $true)][object[]]$Values,
        [Parameter(Mandatory = $true)][string]$Expected
    )

    if ($Values.Count -lt 1) { return $false }
    foreach ($value in $Values) {
        if ([string]$value -ne $Expected) { return $false }
    }
    return $true
}

function Test-GlicValues {
    param(
        [Parameter(Mandatory = $true)]$Details,
        [Parameter(Mandatory = $true)][string]$Country,
        [Parameter(Mandatory = $true)][string]$PermanentCountry,
        [bool]$Eligible = $true
    )

    $eligibleLiteral = if ($Eligible) { 'true' } else { 'false' }
    return (
        (Test-AllValuesEqual -Values $Details.EligibleValues -Expected $eligibleLiteral) -and
        (Test-AllValuesEqual -Values $Details.CountryValues -Expected $Country) -and
        (Test-AllValuesEqual -Values $Details.PermanentCountryValues -Expected $PermanentCountry)
    )
}

function Test-GlicConfigured {
    param(
        [Parameter(Mandatory = $true)]$Details,
        [string]$Country = $script:TargetCountry,
        [bool]$Eligible = $true
    )

    return (Test-GlicValues -Details $Details -Country $Country -PermanentCountry $Country -Eligible $Eligible)
}

function Get-SingleUniqueValue {
    param(
        [Parameter(Mandatory = $true)][object[]]$Values,
        [Parameter(Mandatory = $true)][string]$FieldName
    )

    $uniqueValues = @($Values | ForEach-Object { ([string]$_).ToLowerInvariant() } | Select-Object -Unique)
    if ($uniqueValues.Count -ne 1) {
        throw "备份中的 $FieldName 存在多个不同值，无法安全判断应该恢复哪一个。"
    }
    return [string]$uniqueValues[0]
}

function Set-GlicTextValues {
    param(
        [Parameter(Mandatory = $true)][string]$Text,
        [Parameter(Mandatory = $true)][bool]$Eligible,
        [Parameter(Mandatory = $true)][string]$Country,
        [Parameter(Mandatory = $true)][string]$PermanentCountry
    )

    if (-not (Test-JsonText -Text $Text)) {
        throw 'Local State 不是有效 JSON，工具未作修改。'
    }

    $details = Get-GlicDetails -Text $Text
    Assert-RequiredFields -Details $details
    $eligibleLiteral = if ($Eligible) { 'true' } else { 'false' }

    $eligibleEvaluator = [System.Text.RegularExpressions.MatchEvaluator]{
        param($match)
        return $match.Groups['prefix'].Value + $eligibleLiteral
    }
    $countryEvaluator = [System.Text.RegularExpressions.MatchEvaluator]{
        param($match)
        return $match.Groups['prefix'].Value + $Country + $match.Groups['suffix'].Value
    }
    $permanentEvaluator = [System.Text.RegularExpressions.MatchEvaluator]{
        param($match)
        return $match.Groups['prefix'].Value + $PermanentCountry + $match.Groups['suffix'].Value
    }

    $updatedText = [regex]::Replace($Text, $script:EligiblePattern, $eligibleEvaluator)
    $updatedText = [regex]::Replace($updatedText, $script:CountryPattern, $countryEvaluator)
    $updatedText = [regex]::Replace($updatedText, $script:PermanentCountryPattern, $permanentEvaluator)

    if (-not (Test-JsonText -Text $updatedText)) {
        throw '修改后的临时内容不是有效 JSON，工具未替换原文件。'
    }

    $updatedDetails = Get-GlicDetails -Text $updatedText
    if (-not (Test-GlicValues -Details $updatedDetails -Country $Country -PermanentCountry $PermanentCountry -Eligible $Eligible)) {
        throw '修改后的字段校验失败，工具未替换原文件。'
    }

    return $updatedText
}

function Test-FileHasUtf8Bom {
    param([Parameter(Mandatory = $true)][string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    return ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
}

function Write-JsonAtomically {
    param(
        [Parameter(Mandatory = $true)][string]$TargetPath,
        [Parameter(Mandatory = $true)][string]$Text
    )

    $directory = Split-Path -Parent $TargetPath
    if (-not (Test-Path -LiteralPath $directory)) {
        throw "目录不存在：$directory"
    }

    $operationId = [guid]::NewGuid().ToString('N')
    $temporaryPath = Join-Path $directory ('.gemini-chrome-recovery.' + $operationId + '.tmp')
    $rollbackPath = Join-Path $directory ('.gemini-chrome-recovery.' + $operationId + '.rollback')
    $useBom = Test-FileHasUtf8Bom -Path $TargetPath
    $encoding = New-Object System.Text.UTF8Encoding($useBom)
    $replaceSucceeded = $false

    try {
        [System.IO.File]::WriteAllText($temporaryPath, $Text, $encoding)
        $temporaryText = Read-TextFile -Path $temporaryPath
        if (-not (Test-JsonText -Text $temporaryText)) {
            throw '临时文件 JSON 校验失败。'
        }

        if (Test-Path -LiteralPath $TargetPath) {
            [System.IO.File]::Replace($temporaryPath, $TargetPath, $rollbackPath, $true)
        } else {
            [System.IO.File]::Move($temporaryPath, $TargetPath)
        }
        $writtenText = Read-TextFile -Path $TargetPath
        if (-not (Test-JsonText -Text $writtenText)) {
            throw '原子替换后的目标文件 JSON 校验失败。'
        }
        $replaceSucceeded = $true
    } finally {
        if (Test-Path -LiteralPath $temporaryPath) {
            Remove-Item -LiteralPath $temporaryPath -Force -ErrorAction SilentlyContinue
        }
        if ($replaceSucceeded -and (Test-Path -LiteralPath $rollbackPath)) {
            Remove-Item -LiteralPath $rollbackPath -Force -ErrorAction SilentlyContinue
        }
    }
}

function Replace-FileAtomicallyFromFile {
    param(
        [Parameter(Mandatory = $true)][string]$SourcePath,
        [Parameter(Mandatory = $true)][string]$TargetPath
    )

    $directory = Split-Path -Parent $TargetPath
    $operationId = [guid]::NewGuid().ToString('N')
    $temporaryPath = Join-Path $directory ('.gemini-chrome-recovery.' + $operationId + '.tmp')
    $rollbackPath = Join-Path $directory ('.gemini-chrome-recovery.' + $operationId + '.rollback')
    $replaceSucceeded = $false

    try {
        [System.IO.File]::Copy($SourcePath, $temporaryPath, $false)
        $temporaryText = Read-TextFile -Path $temporaryPath
        if (-not (Test-JsonText -Text $temporaryText)) {
            throw '备份副本 JSON 校验失败。'
        }

        if (Test-Path -LiteralPath $TargetPath) {
            [System.IO.File]::Replace($temporaryPath, $TargetPath, $rollbackPath, $true)
        } else {
            [System.IO.File]::Move($temporaryPath, $TargetPath)
        }
        $restoredText = Read-TextFile -Path $TargetPath
        if (-not (Test-JsonText -Text $restoredText)) {
            throw '完整恢复后的目标文件 JSON 校验失败。'
        }
        $replaceSucceeded = $true
    } finally {
        if (Test-Path -LiteralPath $temporaryPath) {
            Remove-Item -LiteralPath $temporaryPath -Force -ErrorAction SilentlyContinue
        }
        if ($replaceSucceeded -and (Test-Path -LiteralPath $rollbackPath)) {
            Remove-Item -LiteralPath $rollbackPath -Force -ErrorAction SilentlyContinue
        }
    }
}

function Get-ChromeProcessCount {
    param([int]$ProcessCountOverride = -1)

    if ($ProcessCountOverride -ge 0) { return $ProcessCountOverride }
    return @(Get-Process -Name chrome -ErrorAction SilentlyContinue).Count
}

function Assert-ChromeClosed {
    param([int]$ProcessCountOverride = -1)

    $processCount = Get-ChromeProcessCount -ProcessCountOverride $ProcessCountOverride
    if ($processCount -gt 0) {
        $script:LastExitCode = 1
        Write-Host "`n[已阻止] 检测到 $processCount 个 Chrome 进程。" -ForegroundColor Yellow
        Write-Host '请先保存网页内容并彻底退出 Chrome，然后重新运行本操作。' -ForegroundColor Yellow
        return $false
    }
    return $true
}

function Assert-StateFile {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Label
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        throw "$Label 不存在：$Path"
    }
    $text = Read-TextFile -Path $Path
    if (-not (Test-JsonText -Text $text)) {
        throw "$Label 不是有效 JSON：$Path"
    }
    $details = Get-GlicDetails -Text $text
    Assert-RequiredFields -Details $details
    return [pscustomobject]@{ Text = $text; Details = $details }
}

function Ensure-OriginalBackup {
    param(
        [Parameter(Mandatory = $true)]$Paths,
        [Parameter(Mandatory = $true)][string]$CurrentText
    )

    if (Test-Path -LiteralPath $Paths.Backup) {
        $null = Assert-StateFile -Path $Paths.Backup -Label '原始备份'
        Write-Host "[备份] 已存在，保持不变：$($Paths.Backup)" -ForegroundColor DarkCyan
        return
    }

    if (-not (Test-JsonText -Text $CurrentText)) {
        throw '当前 Local State 无效，不能据此创建备份。'
    }

    try {
        [System.IO.File]::Copy($Paths.LocalState, $Paths.Backup, $false)
        $null = Assert-StateFile -Path $Paths.Backup -Label '新建备份'
        Write-Host "[备份] 已首次创建：$($Paths.Backup)" -ForegroundColor Green
    } catch {
        if (Test-Path -LiteralPath $Paths.Backup) {
            Remove-Item -LiteralPath $Paths.Backup -Force -ErrorAction SilentlyContinue
        }
        throw
    }
}

function Get-ChromeExecutableInfo {
    $candidates = @()
    if ($env:ProgramFiles) {
        $candidates += Join-Path $env:ProgramFiles 'Google\Chrome\Application\chrome.exe'
    }
    if (${env:ProgramFiles(x86)}) {
        $candidates += Join-Path ${env:ProgramFiles(x86)} 'Google\Chrome\Application\chrome.exe'
    }
    if ($env:LOCALAPPDATA) {
        $candidates += Join-Path $env:LOCALAPPDATA 'Google\Chrome\Application\chrome.exe'
    }

    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate) {
            $item = Get-Item -LiteralPath $candidate
            return [pscustomobject]@{ Path = $candidate; Version = $item.VersionInfo.ProductVersion }
        }
    }
    return $null
}

function Format-Values {
    param([object[]]$Values)

    if ($null -eq $Values -or $Values.Count -eq 0) { return '<缺失>' }
    return (($Values | ForEach-Object { [string]$_ }) -join ', ')
}

function Show-Header {
    Write-Host '============================================================' -ForegroundColor DarkCyan
    Write-Host ' Gemini in Chrome 一键恢复工具' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor DarkCyan
}

function Show-Status {
    param([string]$UserDataPath = $ChromeUserDataPath)

    $paths = Get-ToolPaths -UserDataPath $UserDataPath
    $chromeInfo = Get-ChromeExecutableInfo
    $processCount = Get-ChromeProcessCount

    Write-Host "Chrome 数据目录：$($paths.UserData)"
    Write-Host "当前配置文件：$($paths.LocalState)"
    Write-Host "原始备份位置：$($paths.Backup)"
    if ($null -ne $chromeInfo) {
        Write-Host "Chrome 版本：$($chromeInfo.Version)"
    } else {
        Write-Host 'Chrome 版本：未找到默认安装位置' -ForegroundColor Yellow
    }
    Write-Host "Chrome 进程：$processCount"

    if (-not (Test-Path -LiteralPath $paths.LocalState)) {
        Write-Host '当前状态：Local State 不存在' -ForegroundColor Red
    } else {
        try {
            $state = Assert-StateFile -Path $paths.LocalState -Label '当前 Local State'
            Write-Host ('当前字段：eligible={0}；country={1}；permanent={2}' -f
                (Format-Values -Values $state.Details.EligibleValues),
                (Format-Values -Values $state.Details.CountryValues),
                (Format-Values -Values $state.Details.PermanentCountryValues))
            if (Test-GlicConfigured -Details $state.Details) {
                Write-Host 'Gemini 配置：已就绪（true / us / us）' -ForegroundColor Green
            } else {
                Write-Host 'Gemini 配置：需要修复' -ForegroundColor Yellow
            }
        } catch {
            Write-Host "当前状态：$($_.Exception.Message)" -ForegroundColor Red
        }
    }

    if (Test-Path -LiteralPath $paths.Backup) {
        try {
            $backup = Assert-StateFile -Path $paths.Backup -Label '原始备份'
            $backupItem = Get-Item -LiteralPath $paths.Backup
            Write-Host ('备份字段：eligible={0}；country={1}；permanent={2}' -f
                (Format-Values -Values $backup.Details.EligibleValues),
                (Format-Values -Values $backup.Details.CountryValues),
                (Format-Values -Values $backup.Details.PermanentCountryValues))
            Write-Host "备份时间：$($backupItem.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss'))"
        } catch {
            Write-Host "备份状态：$($_.Exception.Message)" -ForegroundColor Red
        }
    } else {
        Write-Host '备份状态：尚不存在；首次实际修复前会创建一次。' -ForegroundColor Yellow
    }

    if ($processCount -gt 0) {
        Write-Host '写入保护：Chrome 正在运行，修复与恢复操作会被拒绝。' -ForegroundColor Yellow
    } else {
        Write-Host '写入保护：Chrome 已关闭，可以执行修改。' -ForegroundColor Green
    }
}

function Invoke-Repair {
    param(
        [string]$UserDataPath = $ChromeUserDataPath,
        [int]$ProcessCountOverride = -1
    )

    $script:LastExitCode = 0
    if (-not (Assert-ChromeClosed -ProcessCountOverride $ProcessCountOverride)) { return $false }
    $paths = Get-ToolPaths -UserDataPath $UserDataPath

    try {
        $state = Assert-StateFile -Path $paths.LocalState -Label '当前 Local State'
        if (Test-GlicConfigured -Details $state.Details) {
            Write-Host "`n[无需修改] Gemini 字段已经是 true / us / us。" -ForegroundColor Green
            return $true
        }

        Ensure-OriginalBackup -Paths $paths -CurrentText $state.Text
        $updatedText = Set-GlicTextValues -Text $state.Text -Eligible $true -Country $script:TargetCountry -PermanentCountry $script:TargetCountry
        Write-JsonAtomically -TargetPath $paths.LocalState -Text $updatedText

        $verified = Assert-StateFile -Path $paths.LocalState -Label '修改后的 Local State'
        if (-not (Test-GlicConfigured -Details $verified.Details)) {
            throw '写入后的最终字段校验失败。'
        }

        Write-Host "`n[成功] Gemini 字段已恢复为 true / us / us。" -ForegroundColor Green
        Write-Host "原始备份保持不变：$($paths.Backup)" -ForegroundColor DarkCyan
        return $true
    } catch {
        $script:LastExitCode = 2
        Write-Host "`n[失败] $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
}

function Invoke-Undo {
    param(
        [string]$UserDataPath = $ChromeUserDataPath,
        [int]$ProcessCountOverride = -1
    )

    $script:LastExitCode = 0
    if (-not (Assert-ChromeClosed -ProcessCountOverride $ProcessCountOverride)) { return $false }
    $paths = Get-ToolPaths -UserDataPath $UserDataPath

    try {
        $state = Assert-StateFile -Path $paths.LocalState -Label '当前 Local State'
        $backup = Assert-StateFile -Path $paths.Backup -Label '原始备份'
        $targetEligibleLiteral = Get-SingleUniqueValue -Values $backup.Details.EligibleValues -FieldName 'is_glic_eligible'
        $targetCountry = Get-SingleUniqueValue -Values $backup.Details.CountryValues -FieldName 'variations_country'
        $targetPermanentCountry = Get-SingleUniqueValue -Values $backup.Details.PermanentCountryValues -FieldName 'variations_permanent_consistency_country'
        $targetEligible = ($targetEligibleLiteral -eq 'true')

        if (Test-GlicValues -Details $state.Details -Country $targetCountry -PermanentCountry $targetPermanentCountry -Eligible $targetEligible) {
            Write-Host "`n[无需修改] 三个字段已经与原始备份一致。" -ForegroundColor Green
            return $true
        }

        $updatedText = Set-GlicTextValues -Text $state.Text -Eligible $targetEligible -Country $targetCountry -PermanentCountry $targetPermanentCountry
        Write-JsonAtomically -TargetPath $paths.LocalState -Text $updatedText

        $verified = Assert-StateFile -Path $paths.LocalState -Label '撤销后的 Local State'
        if (-not (Test-GlicValues -Details $verified.Details -Country $targetCountry -PermanentCountry $targetPermanentCountry -Eligible $targetEligible)) {
            throw '撤销后的最终字段校验失败。'
        }

        Write-Host "`n[成功] 仅三个 Gemini 字段已按原始备份撤销。" -ForegroundColor Green
        Write-Host '其他 Chrome 配置保持当前值，不会被旧备份覆盖。' -ForegroundColor DarkCyan
        return $true
    } catch {
        $script:LastExitCode = 2
        Write-Host "`n[失败] $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
}

function Invoke-EmergencyRestore {
    param(
        [string]$UserDataPath = $ChromeUserDataPath,
        [string]$RestoreConfirmation = '',
        [int]$ProcessCountOverride = -1
    )

    $script:LastExitCode = 0
    if (-not (Assert-ChromeClosed -ProcessCountOverride $ProcessCountOverride)) { return $false }
    $paths = Get-ToolPaths -UserDataPath $UserDataPath

    if ([string]::IsNullOrWhiteSpace($RestoreConfirmation)) {
        Write-Host "`n[危险操作] 这会用整份旧备份覆盖当前 Local State。" -ForegroundColor Red
        Write-Host '只应在当前文件损坏、Chrome 无法读取时使用。' -ForegroundColor Yellow
        $RestoreConfirmation = Read-Host '请输入 RESTORE 确认'
    }

    if ($RestoreConfirmation -cne 'RESTORE') {
        $script:LastExitCode = 1
        Write-Host "`n[已取消] 未输入精确的 RESTORE，未修改任何文件。" -ForegroundColor Yellow
        return $false
    }

    try {
        $null = Assert-StateFile -Path $paths.Backup -Label '原始备份'
        Replace-FileAtomicallyFromFile -SourcePath $paths.Backup -TargetPath $paths.LocalState
        $null = Assert-StateFile -Path $paths.LocalState -Label '完整恢复后的 Local State'
        Write-Host "`n[成功] 已从以下位置完整恢复：$($paths.Backup)" -ForegroundColor Green
        return $true
    } catch {
        $script:LastExitCode = 2
        Write-Host "`n[失败] $($_.Exception.Message)" -ForegroundColor Red
        return $false
    }
}

function Assert-SelfTest {
    param(
        [Parameter(Mandatory = $true)][bool]$Condition,
        [Parameter(Mandatory = $true)][string]$Name
    )

    if (-not $Condition) { throw "自测失败：$Name" }
    Write-Host "[PASS] $Name" -ForegroundColor Green
}

function Write-TestFixture {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Text
    )

    $directory = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory)) {
        [void][System.IO.Directory]::CreateDirectory($directory)
    }
    [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding($false)))
}

function Invoke-SelfTest {
    $script:LastExitCode = 0
    $testRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('gemini-chrome-recovery-' + [guid]::NewGuid().ToString('N'))

    try {
        [void][System.IO.Directory]::CreateDirectory($testRoot)
        $baseText = '{"variations_country":"cn","variations_permanent_consistency_country":["151.0.0.0","cn"],"glic":{"is_glic_eligible":false},"unrelated":"keep"}'

        $repaired = Set-GlicTextValues -Text $baseText -Eligible $true -Country 'us' -PermanentCountry 'us'
        $repairedDetails = Get-GlicDetails -Text $repaired
        Assert-SelfTest -Condition (Test-GlicConfigured -Details $repairedDetails) -Name 'cn/false 可转换为 us/true'

        $repairedAgain = Set-GlicTextValues -Text $repaired -Eligible $true -Country 'us' -PermanentCountry 'us'
        Assert-SelfTest -Condition ($repairedAgain -ceq $repaired) -Name '已启用状态重复执行保持文本不变'

        $multipleText = '{"variations_country":"cn","variations_permanent_consistency_country":["151","cn"],"is_glic_eligible":false,"nested":{"variations_country":"jp","variations_permanent_consistency_country":["150","jp"],"is_glic_eligible":false}}'
        $multipleRepaired = Set-GlicTextValues -Text $multipleText -Eligible $true -Country 'us' -PermanentCountry 'us'
        Assert-SelfTest -Condition (Test-GlicConfigured -Details (Get-GlicDetails -Text $multipleRepaired)) -Name '多个同名字段全部更新并通过校验'

        $missingFieldRejected = $false
        try {
            $null = Set-GlicTextValues -Text '{"variations_country":"cn"}' -Eligible $true -Country 'us' -PermanentCountry 'us'
        } catch {
            $missingFieldRejected = $true
        }
        Assert-SelfTest -Condition $missingFieldRejected -Name '缺少字段时拒绝写入'
        Assert-SelfTest -Condition (-not (Test-JsonText -Text '{broken')) -Name '损坏 JSON 可被识别'

        $casePath = Join-Path $testRoot 'case'
        $localStatePath = Join-Path $casePath 'Local State'
        $backupPath = Join-Path $casePath 'Local State.bak'
        Write-TestFixture -Path $localStatePath -Text $baseText
        $beforeBlockedHash = (Get-FileHash -LiteralPath $localStatePath -Algorithm SHA256).Hash
        $null = Invoke-Repair -UserDataPath $casePath -ProcessCountOverride 1
        $afterBlockedHash = (Get-FileHash -LiteralPath $localStatePath -Algorithm SHA256).Hash
        Assert-SelfTest -Condition ($beforeBlockedHash -eq $afterBlockedHash -and -not (Test-Path -LiteralPath $backupPath)) -Name 'Chrome 运行时禁止写入和创建备份'

        $firstRepairSucceeded = Invoke-Repair -UserDataPath $casePath -ProcessCountOverride 0
        $firstRepairDetails = Get-GlicDetails -Text (Read-TextFile -Path $localStatePath)
        Assert-SelfTest -Condition ($firstRepairSucceeded -and (Test-Path -LiteralPath $backupPath) -and (Test-GlicConfigured -Details $firstRepairDetails)) -Name '缺少备份时首次修复会创建备份并完成修复'
        $backupHash = (Get-FileHash -LiteralPath $backupPath -Algorithm SHA256).Hash

        Write-TestFixture -Path $localStatePath -Text $baseText
        $secondRepairSucceeded = Invoke-Repair -UserDataPath $casePath -ProcessCountOverride 0
        $backupHashAfterSecondRepair = (Get-FileHash -LiteralPath $backupPath -Algorithm SHA256).Hash
        Assert-SelfTest -Condition ($secondRepairSucceeded -and $backupHash -eq $backupHashAfterSecondRepair) -Name '已有 Local State.bak 永不覆盖'

        $currentText = Read-TextFile -Path $localStatePath
        $currentText = $currentText.Replace('"unrelated":"keep"', '"unrelated":"new-value"')
        Write-TestFixture -Path $localStatePath -Text $currentText
        $undoSucceeded = Invoke-Undo -UserDataPath $casePath -ProcessCountOverride 0
        $undoText = Read-TextFile -Path $localStatePath
        $undoDetails = Get-GlicDetails -Text $undoText
        $undoPreservedOtherData = $undoText.Contains('"unrelated":"new-value"')
        Assert-SelfTest -Condition ($undoSucceeded -and (Test-GlicConfigured -Details $undoDetails -Country 'cn' -Eligible $false) -and $undoPreservedOtherData) -Name '字段级撤销保留后续无关配置'

        $beforeWrongConfirmationHash = (Get-FileHash -LiteralPath $localStatePath -Algorithm SHA256).Hash
        $null = Invoke-EmergencyRestore -UserDataPath $casePath -RestoreConfirmation 'WRONG' -ProcessCountOverride 0
        $afterWrongConfirmationHash = (Get-FileHash -LiteralPath $localStatePath -Algorithm SHA256).Hash
        Assert-SelfTest -Condition ($beforeWrongConfirmationHash -eq $afterWrongConfirmationHash) -Name '紧急恢复必须精确输入 RESTORE'

        $emergencyRestoreSucceeded = Invoke-EmergencyRestore -UserDataPath $casePath -RestoreConfirmation 'RESTORE' -ProcessCountOverride 0
        Assert-SelfTest -Condition ($emergencyRestoreSucceeded -and (Read-TextFile -Path $localStatePath) -ceq (Read-TextFile -Path $backupPath)) -Name '紧急恢复可精确还原整份备份'

        Write-Host "`n全部自测通过。测试数据位于临时目录，现已清理。" -ForegroundColor Green
        $script:LastExitCode = 0
        return $true
    } catch {
        $script:LastExitCode = 2
        Write-Host "`n[SELFTEST FAILED] $($_.Exception.Message)" -ForegroundColor Red
        return $false
    } finally {
        if (Test-Path -LiteralPath $testRoot) {
            Remove-Item -LiteralPath $testRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function Pause-Menu {
    $null = Read-Host "`n按 Enter 返回菜单"
}

function Invoke-Menu {
    while ($true) {
        Clear-Host
        Show-Header
        Show-Status
        Write-Host "`n[1] 一键修复 Gemini（设置为 true / us / us）" -ForegroundColor Cyan
        Write-Host '[2] 字段级撤销（仅恢复备份中的三个字段）'
        Write-Host '[3] 紧急完整恢复 Local State.bak' -ForegroundColor Yellow
        Write-Host '[4] 刷新状态'
        Write-Host '[0] 退出'
        $choice = Read-Host "`n请选择"

        switch ($choice) {
            '1' { $null = Invoke-Repair; Pause-Menu }
            '2' { $null = Invoke-Undo; Pause-Menu }
            '3' { $null = Invoke-EmergencyRestore; Pause-Menu }
            '4' { continue }
            '0' { return }
            default {
                Write-Host '无效选项。' -ForegroundColor Yellow
                Start-Sleep -Milliseconds 800
            }
        }
    }
}

switch ($Action) {
    'Menu' {
        Invoke-Menu
    }
    'Status' {
        Show-Header
        Show-Status
    }
    'Repair' {
        $null = Invoke-Repair
    }
    'Undo' {
        $null = Invoke-Undo
    }
    'EmergencyRestore' {
        $null = Invoke-EmergencyRestore -RestoreConfirmation $Confirmation
    }
    'SelfTest' {
        $null = Invoke-SelfTest
    }
}

exit $script:LastExitCode
