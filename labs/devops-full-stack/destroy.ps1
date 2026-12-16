. "$PSScriptRoot/common.ps1"
$instance = Assert-LabIdentity
$state = Read-LabState
if ($state.LabId -ne 'devops-full-20261215' -or $state.InstanceId -ne $script:LabInstance) { throw 'Lab manifest mismatch.' }
$original = @($state.OriginalSecurityGroups)
$allowed = @($original)
if ($state.Outputs) { $allowed += $state.Outputs.AppSecurityGroupId }
foreach ($group in $instance.SecurityGroups) { if ($allowed -notcontains $group.GroupId) { throw 'Instance security groups changed outside this lab; stopped.' } }
$null = Invoke-LabAws -Arguments (@('ec2','modify-instance-attribute','--instance-id',$script:LabInstance,'--groups') + $original)
$remove = (Get-Content -LiteralPath "$PSScriptRoot/remove-app.sh" -Raw).Replace('__LAB_ID__',$state.LabId)
$result = Wait-LabShell (Send-LabShell $remove 'Authorised teardown of only the new temporary full lab app')
Write-Output $result.StandardOutputContent
if ($state.StackId) {
    $info = Invoke-LabAws -Arguments @('cloudformation','describe-stacks','--stack-name',$state.StackId)
    $tag = @($info.Stacks[0].Tags | Where-Object {$_.Key -eq 'LabId'})
    if ($tag.Count -ne 1 -or $tag[0].Value -ne $state.LabId) { throw 'Stack ownership tag mismatch; stopped.' }
    $null = Invoke-LabAws -Arguments @('cloudformation','delete-stack','--stack-name',$state.StackId)
    Write-Output ('STACK_DELETION_STARTED=' + $state.StackId)
    $state.Status='teardown-started'
    Save-LabState $state
    $null = Invoke-LabAws -Arguments @('cloudformation','wait','stack-delete-complete','--stack-name',$state.StackId)
    Write-Output 'STACK_DELETION_CONFIRMED=YES'
}
$state.Status='destroyed'
$state | Add-Member -NotePropertyName DestroyedAtUTC -NotePropertyValue (Get-Date).ToUniversalTime().ToString('o') -Force
Save-LabState $state
