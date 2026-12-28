package identite

const (
	ImageKeycloak              = "quay.io/keycloak/keycloak:26.8.4-2@sha256:d6fa62cdbf02f731d58ecc23d26dc90d3696a7bd839d6452189ad19b454bb165"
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
