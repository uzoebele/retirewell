# Complete EC2 troubleshooting lab

The user requested a real app, a load balancer, troubleshooting, and teardown afterward.

## The system we build

Browser (HTTP port 80) → internet-facing AWS Application Load Balancer →
nginx on the existing private EC2 (port 8090) → Python task app (localhost port 9000) → SQLite file.

The app can add, complete and remove made-up tasks. `/health` checks the app and its database.
This is a learning environment with one backend EC2, not a highly available production service.
The public demo has no login; use dummy data only.

## Files and their purpose

- `app.py`: application source and its simple webpage.
- `stack.json`: all newly created AWS resources, managed together as one CloudFormation stack.
- `common.ps1`: AWS CLI and SSM helpers; checks the account and designated instance.
- `deploy-app.sh`: deploys the app and its dedicated nginx settings to the designated EC2.
- `create-stack.ps1` and `finish-stack.ps1`: create and connect this setup.
- `state.json` (generated): the exact resource IDs, previous instance security groups, and deployment state; no credentials.
- `remove-app.sh` and `destroy.ps1`: remove only this lab and restore the original security-group association.
- `end-day.ps1`: stop the existing EC2 and delete the new AWS stack while preserving the app and checklist on its disk for another day.

## Existing resources we reuse and preserve

- Account `669977209932`, region `us-east-1`.
- `uzo-ec2`: `i-052f9a81e13933d66`, private IP `10.50.2.90`.
- VPC `vpc-00682a1c8be8dbde0` and its internet gateway.
- Public subnet `subnet-078d0cd4efb9d498e` in `us-east-1e`.
- Existing nginx configuration and welcome site on port 8080.
- Original instance security groups and IAM instance profile.

## Resources created for this lab

One ALB, listener, target group, two security groups, one public subnet in another zone,
and that subnet's route table/route/association. All are in one tagged stack.
The instance gets an additional security group allowing port 8090 only from this ALB.
No new EC2, database server, NAT gateway, IAM role, SSH rule, or instance public IP is created.

On the instance we create `/opt/devops-full-lab`, `/var/lib/devops-full-lab`,
`/etc/systemd/system/devops-full-lab.service`, and `/etc/nginx/conf.d/devops-full-lab.conf`.
Dedicated nginx logs are `/var/log/nginx/devops-full-lab.access.log` and `.error.log`.

## Expected incremental cost and end of lab

For light use, budget roughly USD 0.04–0.05/hour for the ALB, capacity usage, and its
two public IPv4 addresses, plus applicable traffic/taxes. Existing EC2, storage and NAT
charges are separate and continue until those pre-existing resources are separately shut down.
Pricing: https://aws.amazon.com/elasticloadbalancing/pricing/ and https://aws.amazon.com/vpc/pricing/.

The user authorised destruction of this new lab when finished. Run `destroy.ps1`, monitor
the stack until deletion completes, and verify its billable resources are gone. It does not
terminate the existing EC2 or delete pre-existing VPC/NAT resources. Keep this source for learning.

For an end-of-day pause, `end-day.ps1` preserves the app/database on the stopped EC2 and
removes the new load balancer/network stack. The old public URL then stops working.
The saved disk and pre-existing NAT gateway/public IP still incur their normal charges.
To resume later, start EC2, wait for SSM, rerun `create-stack.ps1` and then `finish-stack.ps1`
after stack creation. This redeploys the owned app files while retaining its SQLite task data.

No artificial faults are built into the app. Establish the healthy request flow before
introducing reversible failures of actual services, routing, or target registration.
