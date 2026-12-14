package identite

const (
	ImageKeycloak              = "quay.io/keycloak/keycloak:26.8.2-5@sha256:8671e6d0c04be1cbad611282a4f01180c548af08a2b028686b00245e90c24406"
	FichierDuRealm             = "realm-collector.json"
	FichierDesInterdits        = "mots-de-passe-interdits.txt"
	DossierDesInterdits        = "/opt/keycloak/data/password-blacklists/"
	VariableDomaine            = "COLLECTOR_DOMAINE"
	VariableOrigineDev         = "COLLECTOR_ORIGINE_DEV"
	FichierDeConfiguration     = "keycloak.conf"
	DossierDeConfiguration     = "/opt/keycloak/conf/"
	Realm                      = "collector"
	ClientDuSite               = "collector-web"
	ClientTransactions         = "transactions"
	PorteeReserver             = "reserver"
	VariableSecretTransactions = "SECRET_CLIENT_TRANSACTIONS"
	RoleAdmin                  = "admin"
	RoleVendeur                = "vendeur"
	RoleAcheteur               = "acheteur"
)
