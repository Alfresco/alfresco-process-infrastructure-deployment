#!/usr/bin/env bash

ACS_URL=${ACS_URL:-http://host.docker.internal}
REPOSITORY_URL=${REPOSITORY_URL:-${ACS_URL}/alfresco}
REPOSITORY_ADMIN_USER=${REPOSITORY_ADMIN_USER:-admin}
REPOSITORY_ADMIN_PASSWORD=${REPOSITORY_ADMIN_PASSWORD:-admin}

# 5 min timeout
echo "connecting to ${REPOSITORY_URL}"
COUNTER=0
while ! curl --fail -s -o /dev/null "${REPOSITORY_URL}/api/-default-/public/alfresco/versions/1/probes/-ready-"; do
  echo "."
  sleep 5

  (( ++COUNTER ))
  if [ $COUNTER -ge 60 ]; then
    echo "repository unavailable"
    exit 1
  fi
done
echo "connection OK"

# POST a JSON body to the ACS public API. A 409 (the item exists already) is not an error.
acs_post() {
  local DESCRIPTION="$1" API_PATH="$2" BODY="$3"
  echo "${DESCRIPTION}"

  local response_code
  response_code=$(curl -s --output /dev/null --write-out "%{http_code}" -X POST \
    --header 'Content-Type: application/json' --header 'Accept: application/json' \
    --user "${REPOSITORY_ADMIN_USER}:${REPOSITORY_ADMIN_PASSWORD}" \
    -d "${BODY}" "${REPOSITORY_URL}/api/-default-/public/alfresco/versions/1/${API_PATH}") || true

  case "${response_code}" in
    200|201) ;;
    409) echo "already exists, skipping" ;;
    *) echo "failed: ${DESCRIPTION}. HTTP status code: ${response_code}"; exit 1 ;;
  esac

  echo
}

create_user() {
  local ACS_USER="$1"
  local ACS_EMAIL="${2:-${ACS_USER}@example.com}"
  local ACS_PASSWORD="${3:-password}"

  acs_post "create user ${ACS_USER}" "people" "{
    \"id\": \"${ACS_USER}\",
    \"firstName\": \"${ACS_USER}\",
    \"lastName\": \"User\",
    \"email\": \"${ACS_EMAIL}\",
    \"password\": \"${ACS_PASSWORD}\"
  }"
}

create_group() {
  local ACS_GROUP="$1"

  acs_post "create group ${ACS_GROUP}" "groups" "{
    \"id\": \"GROUP_${ACS_GROUP}\"
  }"
}

generate_alfpwd() {
  local LANG=POSIX
  grep -ao '\w' /dev/urandom | tr -d '\n' | dd bs=1 count=64 2>/dev/null
}

add_user_to_group() {
  local ACS_USER="$1" ACS_GROUP="$2"

  acs_post "add user ${ACS_USER} to group ${ACS_GROUP}" "groups/GROUP_${ACS_GROUP}/members" "{
    \"id\": \"${ACS_USER}\",
    \"memberType\": \"PERSON\"
  }"
}
