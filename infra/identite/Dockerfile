ARG KEYCLOAK_BASE_IMAGE=quay.io/keycloak/keycloak:26.8.2-5@sha256:8671e6d0c04be1cbad611282a4f01180c548af08a2b028686b00245e90c24406

FROM ${KEYCLOAK_BASE_IMAGE} AS construction
ENV KC_DB=postgres \
    KC_HEALTH_ENABLED=true \
    KC_METRICS_ENABLED=false \
    KC_FEATURES_DISABLED=impersonation,kerberos,device-flow,ciba,par
RUN /opt/keycloak/bin/kc.sh build

FROM ${KEYCLOAK_BASE_IMAGE}
COPY --from=construction /opt/keycloak/ /opt/keycloak/
COPY --chown=1000:0 infra/identite/realm-collector.json /opt/keycloak/data/import/realm-collector.json
COPY --chown=1000:0 infra/identite/mots-de-passe-interdits.txt /opt/keycloak/data/password-blacklists/mots-de-passe-interdits.txt
COPY --chown=1000:0 infra/identite/keycloak.conf /opt/keycloak/conf/keycloak.conf
USER 1000
ENTRYPOINT ["/opt/keycloak/bin/kc.sh"]
CMD ["start", "--optimized", "--import-realm"]
