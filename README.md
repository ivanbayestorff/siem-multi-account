# Multi-Account AWS Threat Detection with Wazuh

A Wazuh SIEM, deployed with Terraform, that monitors an AWS Organization. It collects CloudTrail activity from every account and host telemetry from the workloads, runs custom detection rules mapped to MITRE ATT&CK, and validates them with attack simulations.

## Architecture

```mermaid
flowchart LR
  subgraph org[AWS Organization]
    subgraph mgmt[Management account]
      trail[CloudTrail<br/>organization trail] --> s3[(S3 log bucket)]
      s3 -- every minute --> wazuh[Wazuh server<br/>private subnet]
      wazuh -- custom rules --> sns[SNS] --> email[Email]
      rules[(S3 rules bucket)] -- SSM State Manager --> wazuh
    end
    subgraph dev[Development account]
      devvm[EC2 workload<br/>Wazuh agent]
    end
    subgraph prod[Production account]
      prodvm[EC2 workload<br/>Wazuh agent]
    end
  end
  dev -. API activity .-> trail
  prod -. API activity .-> trail
  devvm -- VPC peering --> wazuh
  prodvm -- VPC peering --> wazuh
  analyst[Analyst] -- SSM Session Manager --> wazuh
```

## How it works

- **Cloud telemetry:** an organization trail records management events from all accounts and regions in S3. Wazuh's AWS module reads it every minute with the instance role.
- **Host telemetry:** each member account runs an EC2 workload with the Wazuh agent, reporting over VPC peering. File integrity monitoring watches SSH `authorized_keys` in real time.
- **Detection:** custom rules mapped to MITRE ATT&CK. Their alerts are emailed through SNS; Wazuh's built-in rules stay in the dashboard.
- **Detection as code:** each rule is a file in `detections/`. Terraform uploads the files to S3, and an SSM State Manager association on the Wazuh server syncs them, validates the ruleset and hot-reloads it through the Wazuh API, without restarting the manager. A rule that fails validation is rolled back automatically.
- **Network:** every instance sits in a private subnet with no inbound access from the internet and no SSH keys. Outbound traffic leaves through a NAT gateway, S3 traffic through a gateway endpoint, and administration happens over SSM Session Manager.
- **Delivery:** Terraform runs in GitHub Actions with OIDC, so no AWS keys are stored. Pull requests run `plan`; merges to `main` run `apply`.

## Detections

| Rule | MITRE ATT&CK | Detection | Simulated with | Evidence |
|---|---|---|---|---|
| [100100](detections/100100-cloudtrail-logging-disabled.xml) | T1562.008 Disable or Modify Cloud Logs | CloudTrail logging stopped or trail deleted | Stratus Red Team `aws.defense-evasion.cloudtrail-stop` | pending |
| [100101](detections/100101-iam-access-key-created.xml) | T1098.001 Additional Cloud Credentials | Access key created for an IAM user | Stratus Red Team `aws.persistence.iam-backdoor-user` | pending |
| [100102](detections/100102-iam-admin-policy-attached.xml) | T1098.003 Additional Cloud Roles | `AdministratorAccess` attached to a user, role or group | Stratus Red Team `aws.persistence.iam-create-admin-user` | pending |
| [100103](detections/100103-ebs-snapshot-shared.xml) | T1537 Transfer Data to Cloud Account | EBS snapshot shared with another account or made public | Stratus Red Team `aws.exfiltration.ec2-share-ebs-snapshot` | pending |
| [100104](detections/100104-ssh-authorized-keys-changed.xml) | T1098.004 SSH Authorized Keys | `authorized_keys` changed on a workload | Manual change through SSM | pending |

## Design decisions

- **Wazuh in the management account.** This keeps the lab to three accounts. In production, Wazuh would run in a dedicated security account registered as delegated administrator.
- **One NAT gateway per VPC, in a single AZ.** VPC peering is not transitive, so each VPC needs its own egress. Production would add one NAT gateway per AZ.
- **Detection latency.** Polling every minute leaves CloudTrail's delivery to S3, about 5 minutes, as the floor. FIM alerts arrive in seconds.
- **CloudTrail rules hang from four built-in rules.** Wazuh's base CloudTrail rule (80202) only accepts event names from a fixed list, which leaves out `DeleteTrail`, and failed calls branch into the error rules (80203, 80250). Each custom rule is a child of all of them and of the AWS root rule (80200), so it fires for listed and unlisted events, and for successful and denied calls alike.
- **Snapshot sharing is matched on the event text.** Wazuh's AWS module turns single-element lists into objects before analysis, so the field that carries the shared account changes name with the number of accounts. Rule 100103 matches `"add": {"items"` in the event instead, which covers one account, several accounts and public sharing. Found when the first live simulation did not fire.
- **Rules reach the server through SSM, not the boot script.** A rule change is live about a minute after the merge, without rebuilding the server. The association targets the server's tag, so a rebuilt server receives the rules as soon as Wazuh finishes installing.
- **Pipeline role with AdministratorAccess.** The pipeline creates IAM, network, compute and organization-level resources across three accounts. The OIDC trust limits the role to this repository's `main` branch and pull requests.
- **Agent enrollment without a password.** Only the monitored VPCs can reach ports 1514 and 1515.
- **No account identifiers in the repository or in the public logs.** They come from GitHub secrets, are marked sensitive in Terraform and are masked in the workflow.
- **Cost.** About US$ 5 for a 12-hour run: one t3.xlarge server, two t3.small workloads and three NAT gateways.

## Repository layout

```
detections/             Custom detection rules, one file per rule
terraform/modules/
  network/              VPC, NAT gateway and peering with the management VPC
  cloudtrail/           Organization trail and log bucket
  wazuh-server/         Wazuh server, boot script and SNS alert integration
  wazuh-agent/          Monitored workload running the Wazuh agent
  detection-rules/      Rules bucket and the sync run by SSM State Manager
.github/workflows/      Plan, apply and destroy pipeline
docs/screenshots/       Evidence
```

## Stack

AWS Organizations, CloudTrail, EC2, VPC, SNS, Systems Manager · Wazuh 4.14 · Terraform · GitHub Actions · Stratus Red Team
