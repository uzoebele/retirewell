"""Security guardrail.

Removes any security group rule that opens SSH (22), RDP (3389), or all
traffic to the whole internet, then tells the security team.

Trigger: EventBridge, when CloudTrail records AuthorizeSecurityGroupIngress.
"""

import json
import os

import boto3

ec2 = boto3.client("ec2")
sns = boto3.client("sns")

RISKY_PORTS = {22, 3389}  # SSH, RDP: remote logins attackers scan for
OPEN_TO_WORLD = {"0.0.0.0/0", "::/0"}  # every IPv4 / IPv6 address


def is_risky(rule):
    """True if this rule lets the whole internet reach a risky port."""
    if rule.get("IsEgress"):
        return False
    if rule.get("CidrIpv4") not in OPEN_TO_WORLD and rule.get("CidrIpv6") not in OPEN_TO_WORLD:
        return False
    if rule.get("IpProtocol") == "-1":  # "all traffic"
        return True
    low, high = rule.get("FromPort", -1), rule.get("ToPort", -1)
    return any(low <= port <= high for port in RISKY_PORTS)


def handler(event, context):
    detail = event["detail"]
    group_id = detail["requestParameters"]["groupId"]
    who = detail["userIdentity"].get("arn", "unknown")

    # Look at the group's current rules rather than trusting the event,
    # so we act on what is really there now.
    paginator = ec2.get_paginator("describe_security_group_rules")
    rules = [
        rule
        for page in paginator.paginate(Filters=[{"Name": "group-id", "Values": [group_id]}])
        for rule in page["SecurityGroupRules"]
    ]
    risky_ids = [r["SecurityGroupRuleId"] for r in rules if is_risky(r)]

    if not risky_ids:
        print(json.dumps({"group": group_id, "by": who, "action": "none"}))
        return {"revoked": []}

    ec2.revoke_security_group_ingress(GroupId=group_id, SecurityGroupRuleIds=risky_ids)

    message = (
        f"Security guardrail removed {len(risky_ids)} rule(s) from {group_id}.\n"
        f"The rule(s) opened SSH/RDP or all traffic to the internet.\n"
        f"Added by: {who}\n"
        f"Removed rule IDs: {', '.join(risky_ids)}"
    )
    sns.publish(
        TopicArn=os.environ["ALERT_TOPIC_ARN"],
        Subject=f"Guardrail: internet-open rule removed from {group_id}",
        Message=message,
    )
    print(json.dumps({"group": group_id, "by": who, "revoked": risky_ids}))
    return {"revoked": risky_ids}
