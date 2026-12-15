import base64
import hashlib
import json
import os
import re
import shutil
import ssl
import subprocess
import sys
import tarfile
import time
import urllib.request

import boto3

BUCKET = os.environ.get("RULES_BUCKET", "")
EXPECTED_HASH = os.environ.get("RULES_HASH", "")
REGION = os.environ.get("AWS_REGION", "us-east-1")
PREFIX = "rules/"
RULES_DIR = "/var/ossec/etc/rules"
MANIFEST = "/var/lib/wazuh-managed-rules.json"
API = "https://localhost:55000"


def fetch_rules(s3):
    rules = {}
    for page in s3.get_paginator("list_objects_v2").paginate(Bucket=BUCKET, Prefix=PREFIX):
        for obj in page.get("Contents", []):
            name = obj["Key"][len(PREFIX):]
            if name.endswith(".xml") and "/" not in name:
                rules[name] = s3.get_object(Bucket=BUCKET, Key=obj["Key"])["Body"].read()
    return rules


def rules_hash(rules):
    joined = "".join(f"{name}:{hashlib.sha256(rules[name]).hexdigest()}" for name in sorted(rules))
    return hashlib.sha256(joined.encode()).hexdigest()


def wait_for_rules(s3, attempts=30, delay=10):
    for _ in range(attempts):
        rules = fetch_rules(s3)
        if rules_hash(rules) == EXPECTED_HASH:
            return rules
        time.sleep(delay)
    raise RuntimeError("the S3 rules never matched the hash of this deployment")


def write_rule(name, content):
    path = os.path.join(RULES_DIR, name)
    if content is None:
        if os.path.exists(path):
            os.remove(path)
        return
    with open(path, "wb") as f:
        f.write(content)
    shutil.chown(path, "wazuh", "wazuh")
    os.chmod(path, 0o660)


def validate():
    result = subprocess.run(["/var/ossec/bin/wazuh-analysisd", "-t"], capture_output=True, text=True)
    if result.returncode != 0:
        raise RuntimeError(f"ruleset validation failed:\n{result.stdout}{result.stderr}")


def api_password():
    with tarfile.open("/root/wazuh-install-files.tar") as tar:
        passwords = tar.extractfile("wazuh-install-files/wazuh-passwords.txt").read().decode()
    match = re.search(r"api_username:\s*['\"]?wazuh['\"]?\s*\n\s*api_password:\s*['\"]?([\w.*+?-]+)", passwords)
    return match.group(1)


def api_call(method, path, authorization):
    request = urllib.request.Request(API + path, method=method, headers={"Authorization": authorization})
    context = ssl._create_unverified_context()
    with urllib.request.urlopen(request, context=context, timeout=30) as response:
        return json.load(response)


def reload_ruleset(attempts=12, delay=10):
    basic = base64.b64encode(f"wazuh:{api_password()}".encode()).decode()
    for attempt in range(attempts):
        try:
            token = api_call("POST", "/security/user/authenticate", f"Basic {basic}")["data"]["token"]
            result = api_call("PUT", "/manager/analysisd/reload", f"Bearer {token}")["data"]
            break
        except OSError:
            if attempt == attempts - 1:
                raise
            time.sleep(delay)
    if result["total_failed_items"]:
        raise RuntimeError(f"ruleset reload failed: {result['failed_items']}")


def main():
    rules = wait_for_rules(boto3.client("s3", region_name=REGION))
    managed = set()
    if os.path.exists(MANIFEST):
        with open(MANIFEST) as f:
            managed = set(json.load(f))

    backup = {}
    for name in managed | set(rules):
        path = os.path.join(RULES_DIR, name)
        backup[name] = None
        if os.path.exists(path):
            with open(path, "rb") as f:
                backup[name] = f.read()

    try:
        for name in managed - set(rules):
            write_rule(name, None)
        for name, content in rules.items():
            write_rule(name, content)
        validate()
        reload_ruleset()
    except Exception as error:
        for name, content in backup.items():
            write_rule(name, content)
        try:
            reload_ruleset()
        except Exception:
            pass
        sys.exit(f"rules not applied, previous ruleset restored: {error}")

    with open(MANIFEST, "w") as f:
        json.dump(sorted(rules), f)
    print(f"ruleset reloaded with {len(rules)} custom rule files: {', '.join(sorted(rules))}")


if __name__ == "__main__":
    main()
