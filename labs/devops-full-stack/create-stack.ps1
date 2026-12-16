. "$PSScriptRoot/common.ps1"
$instance = Assert-LabIdentity
$labId = 'devops-full-20261215'
if (Test-Path -LiteralPath $script:LabStatePath) {
    $state = Read-LabState
    if ($state.LabId -ne $labId -or $state.InstanceId -ne $script:LabInstance -or $state.Account -ne $script:LabAccount) { throw 'Existing lab manifest does not match this deployment.' }
    if ($state.StackId -and -not $state.NewAwsResourcesDeleted) { Write-Output ('STACK_ALREADY_RECORDED=' + $state.StackId); return }
    if ($state.NewAwsResourcesDeleted) {
        if ($instance.State.Name -ne 'running') { throw 'Start the EC2 and wait for SSM before resuming deployment.' }
        $state.StackId=$null
        $state.AppDeploymentCommandId=$null
        $state.Status='resuming'
    }
} else {
    $state = [pscustomobject][ordered]@{LabId=$labId;Region=$script:LabRegion;Account=$script:LabAccount;InstanceId=$script:LabInstance;VpcId=$instance.VpcId;OriginalSecurityGroups=@($instance.SecurityGroups | ForEach-Object {$_.GroupId});Status='preparing';CreatedAtUTC=(Get-Date).ToUniversalTime().ToString('o')}
}
Save-LabState $state
$app = Get-Content -LiteralPath "$PSScriptRoot/app.py" -Raw -Encoding UTF8
$setup = (Get-Content -LiteralPath "$PSScriptRoot/deploy-app.sh" -Raw -Encoding UTF8).Replace('__APP_SOURCE__',$app).Replace('__LAB_ID__',$labId)
$commandId = $state.AppDeploymentCommandId
if (-not $commandId) { $commandId = Send-LabShell $setup 'Deploy the requested real task app and dedicated nginx proxy' }
$state | Add-Member -NotePropertyName AppDeploymentCommandId -NotePropertyValue $commandId -Force
Save-LabState $state
$result = Wait-LabShell $commandId
Write-Output $result.StandardOutputContent
$state.Status='app-deployed'
Save-LabState $state
$null = Invoke-LabAws -Arguments @('cloudformation','validate-template','--template-body',('file://' + (Join-Path $PSScriptRoot 'stack.json')))
$parameters = @(
 @{ParameterKey='LabId';ParameterValue=$labId},
 @{ParameterKey='VpcId';ParameterValue=$instance.VpcId},
 @{ParameterKey='InstanceId';ParameterValue=$script:LabInstance},
 @{ParameterKey='PublicSubnetA';ParameterValue='subnet-078d0cd4efb9d498e'},
 @{ParameterKey='InternetGatewayId';ParameterValue='igw-09e4122dc2c893057'},
 @{ParameterKey='SecondAZ';ParameterValue='us-east-1a'},
 @{ParameterKey='SecondSubnetCidr';ParameterValue='10.50.3.0/24'}
) | ConvertTo-Json -Compress
$created = Invoke-LabAws -Arguments @('cloudformation','create-stack','--stack-name',$labId,'--template-body',('file://' + (Join-Path $PSScriptRoot 'stack.json')),'--parameters',$parameters,'--tags',("Key=LabId,Value=$labId"),'--on-failure','DELETE')
$state | Add-Member -NotePropertyName StackId -NotePropertyValue $created.StackId -Force
$state | Add-Member -NotePropertyName NewAwsResourcesDeleted -NotePropertyValue $false -Force
$state.Status='stack-creating'
Save-LabState $state
Write-Output ('STACK_CREATING=' + $created.StackId)
