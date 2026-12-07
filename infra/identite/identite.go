package identite

const (
	ImageKeycloak              = "quay.io/keycloak/keycloak:26.8.2@sha256:b12c63c23040beff917078db3d32acfefae21383dc96362cd4b47dd7a9e3ec43"
	FichierDuRealm             = "realm-collector.json"
	Realm                      = "collector"
	ClientDuSite               = "collector-web"
	ClientTransactions         = "transactions"
	PorteeReserver             = "reserver"
	VariableSecretTransactions = "SECRET_CLIENT_TRANSACTIONS"
	RoleAdmin                  = "admin"
	RoleVendeur                = "vendeur"
	RoleAcheteur               = "acheteur"
)
