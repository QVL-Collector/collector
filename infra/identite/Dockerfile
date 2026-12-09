ARG KEYCLOAK_BASE_IMAGE=quay.io/keycloak/keycloak:26.8.2@sha256:b12c63c23040beff917078db3d32acfefae21383dc96362cd4b47dd7a9e3ec43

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
ENV KC_SPI_PASSWORD_POLICY__PASSWORD_BLACKLIST__FALSE_POSITIVE_PROBABILITY=0.000000001
USER 1000
ENTRYPOINT ["/opt/keycloak/bin/kc.sh"]
CMD ["start", "--optimized", "--import-realm"]
