#!/usr/bin/env bash
ACTION=$1
USER=$2
SRCIP=$3

if [ "$ACTION" = "add" ]; then
    logger "Wazuh SOAR: Blocking attacker IP $SRCIP due to SSH brute-force incident"
    ufw insert 1 deny from $SRCIP to any
fi

if [ "$ACTION" = "delete" ]; then
    logger "Wazuh SOAR: Removing block for IP $SRCIP"
    ufw delete deny from $SRCIP to any
fi
