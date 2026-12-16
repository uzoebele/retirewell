. "$PSScriptRoot/common.ps1"
$instance = Assert-LabIdentity
$state = Read-LabState
$stackInfo = Invoke-LabAws -Arguments @('cloudformation','describe-stacks','--stack-name',$state.StackId)
$stack = $stackInfo.Stacks[0]
if ($stack.StackStatus -ne 'CREATE_COMPLETE') { throw ('Stack is not ready: ' + $stack.StackStatus) }
$outputs = @{}
foreach ($item in $stack.Outputs) { $outputs[$item.OutputKey]=$item.OutputValue }
$currentGroups = @($instance.SecurityGroups | ForEach-Object {$_.GroupId})
$expected = @($state.OriginalSecurityGroups)
$allowed = @($expected) + @($outputs.AppSecurityGroupId)
foreach ($group in $currentGroups) { if ($allowed -notcontains $group) { throw 'Instance groups changed unexpectedly; stopped.' } }
$newGroups = @($expected) + @($outputs.AppSecurityGroupId)
$null = Invoke-LabAws -Arguments (@('ec2','modify-instance-attribute','--instance-id',$script:LabInstance,'--groups') + $newGroups)
$state | Add-Member -NotePropertyName Outputs -NotePropertyValue $outputs -Force
$state.Status='deployed'
Save-LabState $state
Write-Output ('LAB_URL=' + $outputs.Url)
Write-Output ('TARGET_GROUP=' + $outputs.TargetGroupArn)
