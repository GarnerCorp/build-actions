#!/usr/bin/env bash

set -e

$GITHUB_ACTION_PATH/../scripts/add-matchers.sh

BUILD_DIRECTORY="."
DOCKERFILE="Dockerfile"

usage() {
  echo "Usage: $0 -r repository -i image_name [-t tag] [-e rc] [-p platform1,platform2...] [-d build_directory] [-f dockerfile] [-c build_context] [-a build_args]"
  exit 1
}

while getopts r:i:t:d:f:p:e:c:a: opt; do
  case "$opt" in
  r)    REPOSITORY="$OPTARG";;
  i)    IMAGE="$OPTARG";;
  t)    TAG="$OPTARG";;
  d)    BUILD_DIRECTORY="$OPTARG";;
  f)    DOCKERFILE="$OPTARG";;
  p)    PLATFORMS="$OPTARG";;
  e)    RC="$OPTARG";;
  c)    BUILD_CONTEXT="$OPTARG";;
  a)    BUILD_ARGS="$OPTARG";;
  [?])  usage;;
  esac
done

for arg in REPOSITORY IMAGE; do
  if [ -z "${!arg}" ]; then
    usage
    exit 1
  fi
done

case "$GITHUB_REF_NAME" in
  master);;
  main);;
  "");;
  *) BRANCH="-$(echo "$GITHUB_REF_NAME" | tr / -)"
esac

PUSH_CONTEXT=${REPOSITORY}/${IMAGE}:${RC:-${TAG}${BRANCH}}

USE_CONTAINER_BUILDER=false
if [ -n "$PLATFORMS" ]; then
  PLATFORM_ARGS="--platform $PLATFORMS"

  if [[ "$PLATFORMS" == *,* ]]; then
    if [ "$(uname)" = "Linux" ]; then
      docker run --rm --privileged multiarch/qemu-user-static --reset -p yes
    fi

    if [ "${USE_BLACKSMITH_BUILDER:-}" != "true" ]; then
      USE_CONTAINER_BUILDER=true
      docker context create multiarch 2> /dev/null || true

      echo ::group::Use buildx-multiarch
      docker buildx use buildx-multiarch ||
        docker buildx create --driver docker-container --use multiarch --name buildx-multiarch
      echo ::end"group"::
    fi
  fi
fi

CACHE_ARGS=()
if [ "${USE_BLACKSMITH_BUILDER:-}" != "true" ] && [ "${CACHE:-}" = "true" ] && [ -n "${ACTIONS_RUNTIME_TOKEN:-}" ] && [ -n "${ACTIONS_RESULTS_URL:-${ACTIONS_CACHE_URL:-}}" ]; then
  if [ "$USE_CONTAINER_BUILDER" != "true" ]; then
    echo ::group::Use buildx-cache
    docker buildx use buildx-cache ||
      docker buildx create --driver docker-container --use --name buildx-cache
    echo ::end"group"::
  fi
  CACHE_SCOPE_VALUE="${CACHE_SCOPE:-$IMAGE}"
  CACHE_MODE_VALUE="${CACHE_MODE:-min}"
  CACHE_ARGS=(
    --cache-from "type=gha,scope=$CACHE_SCOPE_VALUE"
    --cache-to "type=gha,scope=$CACHE_SCOPE_VALUE,mode=$CACHE_MODE_VALUE"
  )
fi

if [ -n "$BUILD_ARGS" ]; then
  BUILD_ARGS="$(echo $BUILD_ARGS | tr ',' ' ' | xargs -n 1 echo --build-arg)"
fi

BUILD_SECRET_ARGS=()
while IFS= read -r build_secret; do
  if [ -n "$build_secret" ]; then
    BUILD_SECRET_ARGS+=(--secret "$build_secret")
  fi
done <<< "${BUILD_SECRETS:-}"

METADATA_FILE=$(mktemp)
trap 'rm -f "$METADATA_FILE"' EXIT

echo $BUILD_ARGS | xargs docker buildx build "${BUILD_SECRET_ARGS[@]}" "${CACHE_ARGS[@]}" --metadata-file "$METADATA_FILE" $PLATFORM_ARGS $BUILD_CONTEXT -t "$PUSH_CONTEXT" -f $BUILD_DIRECTORY/$DOCKERFILE --push
DIGEST=$(jq -r '.["containerimage.digest"] // empty' "$METADATA_FILE")
if [ -z "$DIGEST" ]; then
  DIGEST=$(docker inspect --format='{{ index .RepoDigests 0 }}' "$PUSH_CONTEXT" || true)
  DIGEST="${DIGEST#*@}"
fi

(
  echo "image=$PUSH_CONTEXT"
  echo "digest=$DIGEST"
) >> $GITHUB_OUTPUT
