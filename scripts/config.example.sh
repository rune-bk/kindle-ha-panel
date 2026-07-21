# ============================================================================
#  Configuration — copy the relevant bits to the right places.
#  NOTHING here contains real values; fill in your own. Nothing secret is committed.
# ============================================================================

# ----- On the Kindle (/mnt/us) -----

# Home Assistant base URL, sourced by ha-panel.sh (note the HA_URL= prefix, no trailing slash):
echo 'HA_URL=http://homelab:8123' > /mnt/us/.ha_env

# Long-lived access token (HA -> your profile -> Security -> Create Token):
echo '<HA_LONG_LIVED_TOKEN>' > /mnt/us/.ha_token && chmod 600 /mnt/us/.ha_token

# Then edit the entity IDs at the top of scripts/kindle/ha-panel.sh to match your HA:
#   WEATHER=weather.home
#   LIGHTS="Room 1|light.example_1
#   Room 2|light.example_2
#   Room 3|light.example_3"
#   SENSOR=sensor.example_temperature
#   CAL_ENDPOINT="http://homelab:8899/"   # optional

# ----- On the homelab (Docker) -----

# cal-helper  (calendar):
#   CAL_ICS_URL = your Google Calendar "Secret address in iCal format"
#   CAL_DAYS    = 5
#
# graph-svc   (charts):
#   HA_URL   = http://<ha-host>:<port>
#   HA_TOKEN = <HA_LONG_LIVED_TOKEN>
#
# See docs/05-homelab-services.md for the exact `docker run` commands.
