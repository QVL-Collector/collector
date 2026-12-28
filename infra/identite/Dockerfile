ARG KEYCLOAK_BASE_IMAGE=quay.io/keycloak/keycloak:26.8.4-2@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165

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
