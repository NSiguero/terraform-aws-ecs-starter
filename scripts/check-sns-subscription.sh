#!/usr/bin/env bash
# Fails if any subscription of the topic is still PendingConfirmation.
# Usage: scripts/check-sns-subscription.sh <topic-arn>
set -euo pipefail

topic_arn="${1:?usage: $0 <topic-arn>}"

pending=$(aws sns list-subscriptions-by-topic --topic-arn "$topic_arn" \
  --query "Subscriptions[?SubscriptionArn=='PendingConfirmation'].Endpoint" --output text)

if [ -n "$pending" ]; then
  echo "NOT confirmed: $pending" >&2
  echo "AWS deletes unconfirmed subscriptions after about 3 days. Click the link in the email." >&2
  exit 1
fi
echo "All subscriptions confirmed."
