# Mini SOC - Threat Incident Scenario

This repository contains a complete, production-ready implementation for **Threat Incident Scenario**.

The goal: **detect an SSH brute-force attempt (multiple failed logins) followed by a successful login from the same attacker IP**, then enrich the alert with GeoIP data, forward it to a collaboration channel (Slack/Teams), and automatically block the attacker’s IP at the firewall using a SOAR-style playbook using Wazuh tools.

---

## Repo Layout

```
mini-soc-part2/
├── README.md
├── rules/
│   ├── local_decoder.xml        # Normalizes sshd log events
│   └── local_rules.xml          # Detection and correlation rules
├── integrations/
│   ├── slack.json               # Slack integration template
│   └── block-ip.sh              # SOAR playbook script to block attacker IP
```

---

## Detection Logic

The detection uses **Wazuh decoders + rules**:

1. **Decoder (`local_decoder.xml`)** – ensures SSH failed and success messages always populate `srcip` and `user` fields.

2. **Rules (`local_rules.xml`)**:
   - **100000** → Detects a single failed login attempt.
   - **100010** → Aggregates 3+ failed logins from the **same IP** within 60 seconds.
   - **100020** → Detects a successful login from the **same IP** within 120 seconds after the brute-force attempts.
   - This final rule represents the **incident**.

3. **Enrichment**:
   - GeoIP lookup is enabled in the manager configuration. Alerts now include `geoip.country_name`, `geoip.city_name`, etc.
   - Payload includes metadata: attacker IP, username, context.

---

## Implemented Features

### a) GeoIP Enrichment

Enable in `/var/ossec/etc/ossec.conf`:

```xml
<ossec_config>
  <geoip>
    <enabled>yes</enabled>
    <path>/var/ossec/etc/geoip/</path>
  </geoip>
</ossec_config>
```

- Place MaxMind **GeoLite2** database files in the configured path.
- Restart the Wazuh manager.
- All alerts now include GeoIP context for attacker IPs.

### b) Slack/Teams Integration

Configured in `/var/ossec/etc/ossec.conf`:

```xml
<ossec_config>
  <integration>
    <name>slack</name>
    <hook_url>https://hooks.slack.com/services/XXX/YYY/ZZZ</hook_url>
    <alert_format>json</alert_format>
    <rule_id>100020</rule_id>
  </integration>
</ossec_config>
```

**Template (`integrations/slack.json`)** controls formatting.

Whenever **rule 100020** fires, an alert is sent to Slack (or Teams if configured with a custom script).

### c) SOAR Playbook (Auto-block IP)

We leverage Wazuh’s **active response** framework to automatically block the attacker’s IP.

**Script (`integrations/block-ip.sh`)**

**Configuration snippet in `/var/ossec/etc/ossec.conf`:**
```xml
<command>
  <name>block-ip</name>
  <executable>block-ip.sh</executable>
  <expect>srcip</expect>
  <timeout_allowed>yes</timeout_allowed>
</command>

<active-response>
  <command>block-ip</command>
  <location>all</location>
  <rules_id>100020</rules_id>
</active-response>
```

This means: when rule **100020** fires, Wazuh runs `block-ip.sh` with the attacker’s IP, blocking it at the firewall (UFW in this case).

---

## Testing the Scenario

1. Deploy the custom decoder and rules to `/var/ossec/etc/`.
2. Restart Wazuh manager:
   ```bash
   systemctl restart wazuh-manager
   ```
3. From an agent, simulate events:
   ```bash
   logger -p authpriv.notice 'sshd[1830]: Failed password for invalid user test1 from 203.0.113.5 port 50234 ssh2'
   logger -p authpriv.notice 'sshd[1830]: Failed password for invalid user test1 from 203.0.113.5 port 50234 ssh2'
   logger -p authpriv.notice 'sshd[1830]: Failed password for invalid user test1 from 203.0.113.5 port 50234 ssh2'
   logger -p authpriv.notice 'sshd[1830]: Accepted password for backupuser from 203.0.113.5 port 50234 ssh2'
   ```
4. Validate:
   - In **Wazuh Dashboard**, filter on `rule.id:100020` to confirm the incident.
   - Inspect **Raw JSON** for GeoIP fields.
   - Check **Slack/Teams** channel for the alert.
   - Run `ufw status` on the manager to confirm the attacker IP was blocked.

---

## Conclusion

This repository demonstrates a **complete detection–enrichment–response pipeline**:

- **Detection:** Multi-stage brute-force followed by successful login (correlation logic).
- **Enrichment:** GeoIP lookup for attacker context.
- **Notification:** Alert delivery to Slack/Teams.
- **Response:** Automated firewall block through SOAR-style playbook.

It provides a practical, real-world SOC workflow that is fully automatable via CI/CD, aligning with best practices for modern security operations.

