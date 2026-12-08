#!/usr/bin/env bash
set -euo pipefail
exec > >(tee -a /var/log/practice12-bootstrap.log) 2>&1

# Amazon Linux 2023 supplies Docker from its own repositories.
installed=false
for attempt in 1 2 3 4 5; do
  if dnf install -y docker; then
    installed=true
    break
  fi
  sleep "$((attempt * 5))"
done
if [[ "$installed" != true ]]; then
  echo 'Docker installation failed.' >&2
  exit 1
fi
systemctl enable --now docker
usermod -aG docker ec2-user
docker version
echo 'EC2 bootstrap finished; the application will be installed by GitHub Actions.'
