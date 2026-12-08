#!/usr/bin/env bash
set -Eeuo pipefail

for name in EC2_HOST EC2_SSH_KEY EC2_KNOWN_HOSTS GHCR_TOKEN IMAGE_REF GITHUB_ACTOR GITHUB_SHA; do
  if [[ -z "${!name:-}" ]]; then
    echo "::error::Missing $name. Configure repository Actions secrets and rerun the workflow."
    exit 1
  fi
done
ec2_user="${EC2_USER:-ec2-user}"
[[ "$EC2_HOST" =~ ^[A-Za-z0-9][A-Za-z0-9.-]*$ ]] || exit 2
[[ "$ec2_user" =~ ^[a-z_][a-z0-9_-]*$ ]] || exit 2
[[ "$IMAGE_REF" =~ ^ghcr\.io/[a-z0-9._/-]+@sha256:[a-f0-9]{64}$ ]] || exit 2
[[ "$GITHUB_ACTOR" =~ ^[A-Za-z0-9_-]+(\[bot\])?$ ]] || exit 2
[[ "$GITHUB_SHA" =~ ^[a-f0-9]{40}$ ]] || exit 2

ssh_dir=$(mktemp -d "${RUNNER_TEMP:-/tmp}/practice12-ssh.XXXXXX")
remote_script=''
target="$ec2_user@$EC2_HOST"
ssh_options=(-o BatchMode=yes -o IdentitiesOnly=yes -o ConnectTimeout=20
  -o ServerAliveInterval=15 -o ServerAliveCountMax=4
  -o StrictHostKeyChecking=yes -o "UserKnownHostsFile=$ssh_dir/known_hosts"
  -i "$ssh_dir/id_ec2")
cleanup() {
  result=$?
  trap - EXIT
  if [[ -n "$remote_script" ]]; then
    ssh "${ssh_options[@]}" "$target" "rm -f -- '$remote_script'" >/dev/null 2>&1 || true
  fi
  rm -rf -- "$ssh_dir"
  exit "$result"
}
trap cleanup EXIT
printf '%s\n' "$EC2_SSH_KEY" | tr -d '\r' > "$ssh_dir/id_ec2"
printf '%s\n' "$EC2_KNOWN_HOSTS" | tr -d '\r' > "$ssh_dir/known_hosts"
chmod 600 "$ssh_dir/id_ec2" "$ssh_dir/known_hosts"
ssh-keygen -y -P '' -f "$ssh_dir/id_ec2" >/dev/null
ssh-keygen -F "$EC2_HOST" -f "$ssh_dir/known_hosts" >/dev/null || {
  echo '::error::EC2_KNOWN_HOSTS has no entry for EC2_HOST.'
  exit 1
}
candidate_path=$(ssh "${ssh_options[@]}" "$target" 'umask 077; mktemp /tmp/practice12-deploy.XXXXXX')
[[ "$candidate_path" =~ ^/tmp/practice12-deploy\.[A-Za-z0-9]+$ ]] || exit 2
remote_script="$candidate_path"
scp "${ssh_options[@]}" scripts/deploy.sh "$target:$remote_script"
printf '%s\n' "$GHCR_TOKEN" | ssh "${ssh_options[@]}" "$target" \
  "bash '$remote_script' '$IMAGE_REF' '$GITHUB_ACTOR' '$GITHUB_SHA'"

echo "### Deployment completed" >> "$GITHUB_STEP_SUMMARY"
echo "Revision: $GITHUB_SHA" >> "$GITHUB_STEP_SUMMARY"
echo "URL: http://$EC2_HOST:3000" >> "$GITHUB_STEP_SUMMARY"
