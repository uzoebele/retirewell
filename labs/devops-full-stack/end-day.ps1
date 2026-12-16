. "$PSScriptRoot/common.ps1"
$instance = Assert-LabIdentity
$state = Read-LabState
if ($state.LabId -ne 'devops-full-20261215' -or $state.InstanceId -ne $script:LabInstance) { throw 'Lab manifest mismatch.' }
if ($instance.State.Name -eq 'running') {
    $null = Invoke-LabAws -Arguments @('ec2','stop-instances','--instance-ids',$script:LabInstance)
}
if (-not $state.NewAwsResourcesDeleted) {
    $stackInfo = Invoke-LabAws -Arguments @('cloudformation','describe-stacks','--stack-name',$state.StackId)
    $stack = $stackInfo.Stacks[0]
    $tag = @($stack.Tags | Where-Object {$_.Key -eq 'LabId'})
    if ($tag.Count -ne 1 -or $tag[0].Value -ne $state.LabId) { throw 'Stack ownership mismatch; stopped.' }
    $original = @($state.OriginalSecurityGroups)
    $allowed = @($original) + @($state.Outputs.AppSecurityGroupId)
    foreach ($group in $instance.SecurityGroups) { if ($allowed -notcontains $group.GroupId) { throw 'Instance groups changed outside this lab; stopped.' } }
    $null = Invoke-LabAws -Arguments (@('ec2','modify-instance-attribute','--instance-id',$script:LabInstance,'--groups') + $original)
    $state.Status='end-of-day-network-cleanup'
    Save-LabState $state
    $null = Invoke-LabAws -Arguments @('cloudformation','delete-stack','--stack-name',$state.StackId)
    Write-Output 'TEMPORARY_STACK_DELETION_STARTED=YES'
}
$null = Invoke-LabAws -Arguments @('ec2','wait','instance-stopped','--instance-ids',$script:LabInstance)
Write-Output 'EC2_STOPPED=YES'
if (-not $state.NewAwsResourcesDeleted) {
    $null = Invoke-LabAws -Arguments @('cloudformation','wait','stack-delete-complete','--stack-name',$state.StackId)
}
$state.Status='paused-ec2-stopped-network-deleted'
$state | Add-Member -NotePropertyName NewAwsResourcesDeleted -NotePropertyValue $true -Force
$state | Add-Member -NotePropertyName AppAndDataPreserved -NotePropertyValue $true -Force
$state | Add-Member -NotePropertyName PausedAtUTC -NotePropertyValue (Get-Date).ToUniversalTime().ToString('o') -Force
Save-LabState $state
Write-Output 'TEMPORARY_STACK_DELETION_CONFIRMED=YES'
Write-Output 'APP_AND_CHECKLIST_PRESERVED_ON_EC2_DISK=YES'
