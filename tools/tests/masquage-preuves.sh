#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/lib.sh"
set +e

ECHECS=0

verifier() {
  local nom="$1" entree="$2" attendu="$3" obtenu
  obtenu="$(printf '%s\n' "$entree" | masquer_preuve)"
  if [ "$obtenu" = "$attendu" ]; then
    printf 'ok    %s\n' "$nom"
  else
    printf 'ÉCHEC %s : « %s », attendu « %s »\n' "$nom" "$obtenu" "$attendu"
    ECHECS=$((ECHECS + 1))
  fi
}

verifier compte "arn:aws:iam::123456789012:role/LabRole" "arn:aws:iam::<compte>:role/LabRole"
verifier horodatage-ms "start 1765300000000 fin" "start 1765300000000 fin"
verifier empreinte "sha256:0123456789012345abcdef0123456789012abc" "sha256:0123456789012345abcdef0123456789012abc"
verifier noeud "ip-10-30-24-138.ec2.internal Ready" "ip-<ip-privee>.ec2.internal Ready"
verifier ip-10 'no pg_hba.conf entry for host "10.30.41.163"' 'no pg_hba.conf entry for host "<ip-privee>"'
verifier ip-172 "172.20.0.10 et 172.32.0.1" "<ip-privee> et <ip>"
verifier ip-192 "192.168.1.31" "<ip-privee>"
verifier ip-publique "poste 203.0.113.7/32" "poste <ip>/32"
verifier versions "v1.35.9-eks k6 2.2.0" "v1.35.9-eks k6 2.2.0"
verifier jeton "Authorization: Bearer abc.def-ghi_jkl" "Authorization: Bearer <jeton>"
verifier presignee "?X-Amz-Credential=FAUX%2F20261210&X-Amz-Signature=00ff&x-amz-security-token=abc" \
  "?X-Amz-Credential=<masque>&X-Amz-Signature=<masque>&x-amz-security-token=<masque>"
verifier url-base "postgres://marche_execution:secret@hote:5432/marche" "postgres://<identifiants>@hote:5432/marche"
verifier rds "collector.abcdefgh1234.us-east-1.rds.amazonaws.com" "<hote-rds>"
verifier compteurs "X-Amz-Signature;0;3" "X-Amz-Signature;0;3"

[ "$ECHECS" -eq 0 ] || exit 1
