#!/usr/bin/env bash
# Fails unless the topic has at least one CONFIRMED subscription and none pending.
# AWS deletes an unconfirmed subscription after about 3 days, so "nothing pending"
# alone is not enough: a topic with zero subscriptions means nobody gets the alarms.
# Usage: scripts/check-sns-subscription.sh <topic-arn>
set -euo pipefail

topic_arn="${1:?usage: $0 <topic-arn>}"

# One "SubscriptionArn<TAB>Endpoint" line per subscription. Confirmed ones have a real ARN.
subscriptions=$(aws sns list-subscriptions-by-topic --topic-arn "$topic_arn" \
  --query "Subscriptions[].[SubscriptionArn,Endpoint]" --output text)

confirmed=0
pending=""
while IFS=$'\t' read -r arn endpoint; do
  [ -z "${arn:-}" ] || [ "$arn" = "None" ] && continue
  case "$arn" in
    arn:*) confirmed=$((confirmed + 1)) ;;
    *) pending="$pending $endpoint" ;;
  esac
done <<<"$subscriptions"

if [ -n "$pending" ]; then
  echo "NOT confirmed:$pending" >&2
  echo "AWS deletes unconfirmed subscriptions after about 3 days. Click the link in the email." >&2
  exit 1
fi
if [ "$confirmed" -eq 0 ]; then
  echo "No subscriptions at all on $topic_arn." >&2
  echo "An unconfirmed one may have expired: re-apply Terraform and click the link in the new email." >&2
  exit 1
fi
echo "All $confirmed subscription(s) confirmed."
