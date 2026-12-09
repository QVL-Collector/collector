package identite

const (
	ImageKeycloak              = "quay.io/keycloak/keycloak:26.8.2@sha256:b12c63c23040beff917078db3d32acfefae21383dc96362cd4b47dd7a9e3ec43"
	FichierDuRealm             = "realm-collector.json"
	FichierDesInterdits        = "mots-de-passe-interdits.txt"
	DossierDesInterdits        = "/opt/keycloak/data/password-blacklists/"
	VariableDomaine            = "COLLECTOR_DOMAINE"
	VariableOrigineDev         = "COLLECTOR_ORIGINE_DEV"
	VariableFauxPositifs       = "KC_SPI_PASSWORD_POLICY__PASSWORD_BLACKLIST__FALSE_POSITIVE_PROBABILITY"
	FauxPositifsDeLaListe      = "0.000000001"
	Realm                      = "collector"
	ClientDuSite               = "collector-web"
	ClientTransactions         = "transactions"
	PorteeReserver             = "reserver"
	VariableSecretTransactions = "SECRET_CLIENT_TRANSACTIONS"
	RoleAdmin                  = "admin"
	RoleVendeur                = "vendeur"
	RoleAcheteur               = "acheteur"
)
