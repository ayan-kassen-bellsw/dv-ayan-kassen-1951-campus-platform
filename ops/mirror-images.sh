#!/usr/bin/env bash
# Copy the pinned monitoring and logging images into the project ECR repository.
# Run on a workstation with Docker and an active Learner Lab (or admin) AWS session.
set -euo pipefail

usage() {
  echo 'Usage: ops/mirror-images.sh ECR_REPOSITORY_URI' >&2
  echo '  e.g. ops/mirror-images.sh "$(terraform -chdir=infra output -state="$STATE" -raw ecr_repository_url)"' >&2
  exit 2
}
(( $# == 1 )) || usage
repo_uri=$1
if [[ ! $repo_uri =~ ^([0-9]{12}\.dkr\.ecr\.us-east-1\.amazonaws\.com)/(dv-ayan-kassen-1951-[a-z0-9-]+)$ ]]; then
  echo "Expected the project ECR repository URI, got: $repo_uri" >&2
  exit 2
fi
registry=${BASH_REMATCH[1]}
repository=${BASH_REMATCH[2]}
for tool in aws docker; do
  command -v "$tool" >/dev/null || { echo "$tool is required" >&2; exit 1; }
done
export AWS_PAGER=""
list=$(cd "$(dirname "$0")" && pwd)/observability-images.txt

aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin "$registry" >/dev/null

status=0
while read -r name upstream; do
  [[ -z $name || $name == \#* ]] && continue
  tag="mirror-$name-${upstream##*:}"
  if aws ecr describe-images --region us-east-1 --repository-name "$repository" \
      --image-ids "imageTag=$tag" >/dev/null 2>&1; then
    echo "present  $repo_uri:$tag"
    continue
  fi
  if docker pull --quiet --platform linux/amd64 "$upstream" >/dev/null &&
     docker tag "$upstream" "$repo_uri:$tag" &&
     docker push --quiet "$repo_uri:$tag" >/dev/null; then
    echo "pushed   $repo_uri:$tag  <- $upstream"
  else
    echo "FAILED   $upstream" >&2
    status=1
  fi
done < "$list"
exit "$status"
