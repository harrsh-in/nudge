#!/usr/bin/env bash
# Interactive menu for project tasks: Docker (local Postgres and Redis), migrations, studio, reset, deploy, accounts.
# Runs one task, then exits. All Docker commands go through here. Destructive steps ask first.
# The shared tasks come from ../../app-infra/app-tasks.sh: that folder must lie next to this repository.
set -u

cd "$(dirname "$0")/../api"
source ../../app-infra/app-tasks.sh

app=nudge

# Asks the public addresses, so through Cloudflare and nginx.
check_sites() {
  curl -fsS -o /dev/null https://api-nudge.harrsh.com/health &&
    curl -fsS -o /dev/null https://nudge.harrsh.com/privacy &&
    curl -fsS -o /dev/null https://nudge.harrsh.com/.well-known/assetlinks.json &&
    echo "The API and the web pages answer."
}

# Asks which account and where it is. Sets "email" and "server" of the caller. Fails without an email.
read_account() {
  read -r -p "Email of the account: " email
  [ -n "$email" ] || return 1
  read -r -p "SSH name of the server (empty for this computer): " server
}

# Runs the script $1 of the API with the other arguments, on this computer or on the server, as "server" says.
run_api_script() {
  local script=$1
  shift
  if [ -n "$server" ]; then
    use_server "$server"
    # Without a terminal (-T), so a password can be piped in.
    compose run --rm -T api node "dist/$script.js" "$@"
  else
    pnpm run "$script" "$@"
  fi
}

# Blocks, unblocks or deletes one account, or turns its two-step verification off, as $1 says ("block", "unblock", "delete" or "two-step-off").
manage_user() {
  local command=$1 email server
  read_account || {
    echo "Cancelled."; return 0
  }
  if [ "$command" = block ]; then
    confirm "The phones of '$email' erase the data of the account, unsent changes included, and its subscription stops renewing. Continue?" || return 0
  fi
  if [ "$command" = two-step-off ]; then
    confirm "'$email' then logs in with the password only. Did the request come from this address? Continue?" || return 0
  fi
  if [ "$command" = delete ]; then
    confirm "This erases the account of '$email' for good and stops its subscription. Continue?" || return 0
  fi
  run_api_script manage-user "$command" "$email"
}

# Gives Pro with no purchase, takes it away, or makes the reviewer account, as $1 says ("grant", "remove" or "reviewer").
grant_pro() {
  local command=$1 email server password
  read_account || {
    echo "Cancelled."; return 0
  }
  if [ "$command" = reviewer ]; then
    read -r -s -p "Password of the new account: " password
    echo
    # Piped, so it is in no list of processes and no variable of the container.
    printf '%s' "$password" | run_api_script grant-pro "$command" "$email"
    return
  fi
  if [ "$command" = remove ]; then
    confirm "Without a purchase '$email' loses Pro, and an account older than 48 hours is deleted within an hour. Continue?" || return 0
  fi
  run_api_script grant-pro "$command" "$email"
}

run_app_task() {
  case "$1" in
    "Block a user") manage_user block ;;
    "Unblock a user") manage_user unblock ;;
    "Delete a user") manage_user delete ;;
    "Turn off two-step for a user") manage_user two-step-off ;;
    "Give Pro to a user") grant_pro grant ;;
    "Remove Pro from a user") grant_pro remove ;;
    "Make the reviewer account") grant_pro reviewer ;;
  esac
}

run_menu \
  "Block a user" \
  "Unblock a user" \
  "Delete a user" \
  "Turn off two-step for a user" \
  "Give Pro to a user" \
  "Remove Pro from a user" \
  "Make the reviewer account"
