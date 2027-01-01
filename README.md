<h1 align="center">AWS Multi-Account Detection Engineering and Threat Detection with Wazuh</h1>

<p align="center">
  <img src="https://img.shields.io/badge/AWS-232F3E?style=for-the-badge" alt="AWS">
  <img src="https://img.shields.io/badge/GitHub_Actions-2088FF?style=for-the-badge&logo=githubactions&logoColor=white" alt="GitHub Actions">
  <img src="https://img.shields.io/badge/MITRE_ATT%26CK-C63F1F?style=for-the-badge" alt="MITRE ATT&CK">
  <img src="https://img.shields.io/badge/Stratus_Red_Team-632CA6?style=for-the-badge" alt="Stratus Red Team">
  <img src="https://img.shields.io/badge/Terraform-844FBA?style=for-the-badge&logo=terraform&logoColor=white" alt="Terraform">
  <img src="https://img.shields.io/badge/Wazuh-3595F9?style=for-the-badge" alt="Wazuh">
</p>

## Overview

An attacker with a stolen AWS credential does not need malware. Creating an access key, turning off the audit logs or sharing a disk snapshot with another account are all normal API calls, and they are easy to miss when each account is checked separately. This project is a SIEM built with Wazuh that monitors several AWS accounts from one place. One account runs the Wazuh server and watches two others, development and production. The infrastructure is written in Terraform and deployed through GitHub Actions.

Wazuh receives data from two sources. CloudTrail records the API activity of all accounts in one S3 bucket, which Wazuh reads every minute. On the EC2 instances of the monitored accounts, a Wazuh agent watches for changes to the SSH keys and reports to the server through VPC peering. When an event matches one of the five custom rules, the alert appears in the Wazuh dashboard and is sent by email.

To prove that the rules work, each one was tested with a simulated attack: four with Stratus Red Team and one by hand via SSM.

## Architecture

![Architecture](docs/diagram/architecture.svg)

## Highlights

- **SIEM monitors the whole Organization:** API activity from every account and host activity from the monitored instances are ingested by the Wazuh server.
- **Detections tested with attacks:** five custom rules, each mapped to a MITRE ATT&CK technique and triggered by a simulated attack (Stratus Red Team + SSM).
- **Email alerts:** the analyst is notified by email, through Amazon SNS, as soon as a custom rule fires, with no need to watch the dashboard.
- **Detection as code:** the rules live in [`detections/`](detections). After a merge, they are validated and loaded without restarting Wazuh, and a failed update restores the previous rules.
- **No inbound access from the internet:** every instance runs in a private subnet, and access is only through SSM Session Manager.
- **Automated deployment:** one pipeline run creates all resources across the three accounts.

## Detections

| Rule | Detects | MITRE ATT&CK | Tested with | Account |
|---|---|---|---|---|
| [100100](detections/100100-cloudtrail-logging-disabled.xml) | CloudTrail stopped or deleted | [T1562.008](https://attack.mitre.org/versions/v18/techniques/T1562/008/)<br>Disable or Modify Cloud Logs | [`cloudtrail-stop`](https://stratus-red-team.cloud/attack-techniques/AWS/aws.defense-evasion.cloudtrail-stop/) | Development |
| [100101](detections/100101-iam-access-key-created.xml) | IAM access key created | [T1098.001](https://attack.mitre.org/techniques/T1098/001/)<br>Additional Cloud Credentials | [`iam-backdoor-user`](https://stratus-red-team.cloud/attack-techniques/AWS/aws.persistence.iam-backdoor-user/) | Production |
| [100102](detections/100102-iam-admin-policy-attached.xml) | `AdministratorAccess` attached | [T1098.003](https://attack.mitre.org/techniques/T1098/003/)<br>Additional Cloud Roles | [`iam-create-admin-user`](https://stratus-red-team.cloud/attack-techniques/AWS/aws.persistence.iam-create-admin-user/) | Development |
| [100103](detections/100103-ebs-snapshot-shared.xml) | EBS snapshot shared externally | [T1537](https://attack.mitre.org/techniques/T1537/)<br>Transfer Data to Cloud Account | [`ec2-share-ebs-snapshot`](https://stratus-red-team.cloud/attack-techniques/AWS/aws.exfiltration.ec2-share-ebs-snapshot/) | Production |
| [100104](detections/100104-ssh-authorized-keys-changed.xml) | SSH `authorized_keys` changed | [T1098.004](https://attack.mitre.org/techniques/T1098/004/)<br>SSH Authorized Keys | Manual change (SSM) | Development |

## Evidence

![Wazuh dashboard with seven alerts from the custom rules, covering the five MITRE ATT&CK techniques](docs/screenshots/alerts-overview.png)

<div><b>1. Deployment:</b> the pipeline runs <code>terraform apply</code> and creates the 74 resources.</div>
<details>
<summary>Show screenshot</summary>

![GitHub Actions log of terraform apply: 74 added, 0 changed, 0 destroyed](docs/screenshots/01-terraform-apply.png)

</details>
<br>

<div><b>2. Agents:</b> the development and production instances are connected to the Wazuh server.</div>
<details>
<summary>Show screenshot</summary>

![Wazuh agents page with the development and production agents active](docs/screenshots/02-wazuh-agents.png)

</details>
<br>

<div><b>3. Custom rules:</b> the five rules are loaded in Wazuh.</div>
<details>
<summary>Show screenshot</summary>

![Wazuh rules page with custom rules 100100 to 100104](docs/screenshots/03-custom-rules.png)

</details>
<br>

<div><b>4. MITRE ATT&CK:</b> Wazuh groups the seven alerts by tactic and technique.</div>
<details>
<summary>Show screenshot</summary>

![Wazuh MITRE ATT&CK framework page: four persistence, two defense evasion and one exfiltration alert, in five techniques](docs/screenshots/04-mitre-framework.png)

</details>
<br>

<div><b>5. Attack:</b> Stratus Red Team attack simulation stops a CloudTrail trail.</div>
<details>
<summary>Show screenshot</summary>

![Terminal with Stratus Red Team running aws.defense-evasion.cloudtrail-stop](docs/screenshots/05-stratus-cloudtrail-stop.png)

</details>
<br>

<div><b>6. Alert:</b> "100100-cloudtrail-logging-disabled" shows the security analyst details about the event.</div>
<details>
<summary>Show screenshot</summary>

![Details of the rule 100100 alert: StopLogging, level 12, technique T1562.008](docs/screenshots/06-alert-cloudtrail-stop.png)

</details>
<br>

<div><b>7. Email:</b> each alert is also sent by email, with the technique in the subject.</div>
<details>
<summary>Show screenshot</summary>

![Inbox with seven alert emails sent by Amazon SNS, with the StopLogging subject underlined](docs/screenshots/07-email-alerts.png)

</details>
