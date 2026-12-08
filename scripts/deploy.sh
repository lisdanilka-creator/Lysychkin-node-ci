#!/usr/bin/env bash
set -Eeuo pipefail

image_ref="${1:?Pass the GHCR image reference with a sha256 digest}"
registry_user="${2:?Pass the GitHub actor}"
revision="${3:?Pass the expected Git commit SHA}"
[[ "$image_ref" =~ ^ghcr\.io/[a-z0-9._/-]+@sha256:[a-f0-9]{64}$ ]] || exit 2
[[ "$registry_user" =~ ^[A-Za-z0-9_-]+(\[bot\])?$ ]] || exit 2
[[ "$revision" =~ ^[a-f0-9]{40}$ ]] || exit 2

# The short-lived workflow token arrives over SSH stdin, never as an argument.
IFS= read -r registry_token
[[ -n "$registry_token" ]] || { echo 'Missing registry token.' >&2; exit 2; }
config_dir=$(mktemp -d)
old_renamed=false
switch_started=false
deployment_ok=false

cleanup() {
  result=$?
  trap - EXIT
  if [[ "$deployment_ok" != true && "$switch_started" == true ]]; then
    echo 'Deployment failed; restoring the previous container.' >&2
    sudo -n docker rm -f practice12 >/dev/null 2>&1 || true
    if [[ "$old_renamed" == true ]]; then
      sudo -n docker rename practice12-previous practice12 || true
      sudo -n docker start practice12 >/dev/null || true
    fi
  fi
  rm -rf -- "$config_dir"
  exit "$result"
}
trap cleanup EXIT

cloud_init_status=0
sudo -n cloud-init status --wait || cloud_init_status=$?
# cloud-init uses exit code 2 for recoverable warnings.
if (( cloud_init_status != 0 && cloud_init_status != 2 )); then
  echo 'EC2 bootstrap failed; inspect /var/log/practice12-bootstrap.log.' >&2
  exit 1
fi
sudo -n docker info >/dev/null
printf '%s\n' "$registry_token" | sudo -n docker --config "$config_dir" login ghcr.io \
  --username "$registry_user" --password-stdin
unset registry_token
sudo -n docker --config "$config_dir" pull "$image_ref"

# An unsuccessful pull leaves the current service running.
if sudo -n docker container inspect practice12-previous >/dev/null 2>&1; then
  echo 'A previous deployment needs inspection: practice12-previous exists.' >&2
  exit 1
fi
if sudo -n docker container inspect practice12 >/dev/null 2>&1; then
  sudo -n docker rename practice12 practice12-previous
  old_renamed=true
  switch_started=true
  sudo -n docker stop --time 20 practice12-previous >/dev/null
fi
switch_started=true
sudo -n docker run -d --name practice12 --restart unless-stopped --init \
  --read-only --tmpfs /tmp:rw,noexec,nosuid,size=32m \
  --cap-drop ALL --security-opt no-new-privileges \
  --log-opt max-size=10m --log-opt max-file=3 \
  -p 3000:3000 "$image_ref" >/dev/null

healthy=false
for attempt in {1..30}; do
  status=$(sudo -n docker inspect --format '{{.State.Health.Status}}' practice12)
  if [[ "$status" == healthy ]]; then
    healthy=true
    break
  fi
  [[ "$status" != unhealthy ]] || break
  sleep 2
done
if [[ "$healthy" != true ]]; then
  sudo -n docker logs --tail 50 practice12 >&2 || true
  echo 'The new container failed its health check.' >&2
  exit 1
fi
actual_revision=$(sudo -n docker exec practice12 node -p 'process.env.APP_REVISION')
if [[ "$actual_revision" != "$revision" ]]; then
  echo 'The container revision does not match the requested commit.' >&2
  exit 1
fi
deployment_ok=true
if [[ "$old_renamed" == true ]]; then
  sudo -n docker rm practice12-previous >/dev/null
fi
echo "Deployed revision $revision on port 3000."
