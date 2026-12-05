#!/bin/bash
# Sets the passkey (WebAuthn) policy on the master and inferno realms with kcadm.sh. The operator has
# no field for these settings. Field names are those of Keycloak's RealmRepresentation; "update"
# merges, so every other realm setting is left as it is. Run by the CronJob in realm-policy.yaml.
set -eu

kcadm=/opt/keycloak/bin/kcadm.sh
config=/tmp/kcadm.config
rp_name="Powell's Place"

"$kcadm" config credentials --config "$config" --server http://keycloak.keycloak.svc:8080 \
  --realm master --client admin-cli --user "$KC_USER" --password "$KC_PASSWORD"

for realm in master inferno; do
  echo "Setting the passkey policy on realm $realm"
  "$kcadm" update "realms/$realm" --config "$config" \
    -s webAuthnPolicyPasswordlessPasskeysEnabled=true \
    -s webAuthnPolicyPasswordlessMediation=conditional \
    -s webAuthnPolicyPasswordlessUserVerificationRequirement=required \
    -s webAuthnPolicyPasswordlessResidentKey=required \
    -s 'webAuthnPolicyPasswordlessSignatureAlgorithms=["ES256"]' \
    -s "webAuthnPolicyPasswordlessRpEntityName=$rp_name" \
    -s "webAuthnPolicyRpEntityName=$rp_name"
done
echo done
