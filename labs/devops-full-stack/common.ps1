$ErrorActionPreference = 'Stop'
$env:AWS_PAGER = ''
$env:AWS_CLI_AUTO_PROMPT = 'off'
$env:PYTHONIOENCODING = 'utf-8'
$env:PYTHONUTF8 = '1'
[Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
$OutputEncoding = [Console]::OutputEncoding
$script:LabRegion = 'us-east-1'
$script:LabInstance = 'i-052f9a81e13933d66'
$script:LabAccount = '669977209932'
$script:LabStatePath = Join-Path $PSScriptRoot 'state.json'

function ConvertTo-LabNativeArgument([string]$Value) {
    $escaped = [regex]::Replace($Value, '(\\*)"', '$1$1\"')
    $escaped = [regex]::Replace($escaped, '(\\+)$', '$1$1')
    return '"' + $escaped + '"'
}

function Invoke-LabAws {
    param([Parameter(Mandatory=$true)][string[]]$Arguments, [switch]$TextOutput)
    $nativeArgs = @($Arguments) + @('--region', $script:LabRegion, '--no-cli-pager', '--cli-connect-timeout', '10', '--cli-read-timeout', '25')
    if (-not ($nativeArgs -contains '--output')) { $nativeArgs += @('--output', 'json') }
    $start = New-Object System.Diagnostics.ProcessStartInfo
    $start.FileName = (Get-Command aws).Source
    $start.Arguments = ($nativeArgs | ForEach-Object { ConvertTo-LabNativeArgument $_ }) -join ' '
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.StandardOutputEncoding = New-Object System.Text.UTF8Encoding($false)
    $start.StandardErrorEncoding = New-Object System.Text.UTF8Encoding($false)
    $process = [System.Diagnostics.Process]::Start($start)
    $stdout = $process.StandardOutput.ReadToEnd()
    $stderr = $process.StandardError.ReadToEnd()
    $process.WaitForExit()
    if ($process.ExitCode -ne 0) { throw "AWS command failed ($($process.ExitCode)): $stderr" }
    if ($TextOutput) { return $stdout.Trim() }
    if ($stdout.Trim()) { return ($stdout | ConvertFrom-Json) }
}

function Assert-LabIdentity {
    $identity = Invoke-LabAws -Arguments @('sts','get-caller-identity')
    if ($identity.Account -ne $script:LabAccount) { throw 'Unexpected AWS account; stopped.' }
    $info = Invoke-LabAws -Arguments @('ec2','describe-instances','--instance-ids',$script:LabInstance)
    $instance = $info.Reservations[0].Instances[0]
    if ($instance.VpcId -ne 'vpc-00682a1c8be8dbde0') { throw 'Unexpected lab VPC; stopped.' }
    return $instance
}

function Save-LabState($State) {
    $State | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $script:LabStatePath -Encoding UTF8
}

function Read-LabState {
    if (-not (Test-Path -LiteralPath $script:LabStatePath)) { throw 'Lab state manifest is missing.' }
    return (Get-Content -LiteralPath $script:LabStatePath -Raw | ConvertFrom-Json)
}

function Send-LabShell([string]$Commands, [string]$Comment = 'Temporary full lab operation') {
    $parameters = @{ commands = @($Commands); executionTimeout = @('180') } | ConvertTo-Json -Compress
    return Invoke-LabAws -Arguments @('ssm','send-command','--instance-ids',$script:LabInstance,'--document-name','AWS-RunShellScript','--parameters',$parameters,'--comment',$Comment,'--timeout-seconds','60','--query','Command.CommandId','--output','text') -TextOutput
}

function Receive-LabShell([string]$CommandId) {
    return Invoke-LabAws -Arguments @('ssm','get-command-invocation','--instance-id',$script:LabInstance,'--command-id',$CommandId)
}

function Wait-LabShell([string]$CommandId) {
    for ($attempt=0; $attempt -lt 45; $attempt++) {
        Start-Sleep -Seconds 2
        $result = Receive-LabShell $CommandId
        if ($result.Status -in @('Pending','InProgress','Delayed')) { continue }
        if ($result.Status -ne 'Success') { throw "Remote operation failed: $($result.StandardOutputContent) $($result.StandardErrorContent)" }
        return $result
    }
    throw "Remote operation still running: $CommandId"
}
