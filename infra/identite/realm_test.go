package identite

import (
	"bufio"
	"bytes"
	"encoding/json"
	"net/http"
	"os"
	"slices"
	"strings"
	"testing"
)

const (
	sessionMaximaleMA11 = 28800
	politiqueMA13       = "length(12) and notUsername and notEmail and passwordBlacklist(" + FichierDesInterdits + ")"
	domaineDeProduction = "collector.qvl-project.com"
)

type realmLu struct {
	PasswordPolicy        string `json:"passwordPolicy"`
	SsoSessionMaxLifespan int    `json:"ssoSessionMaxLifespan"`
}

func TestRealmPolitiqueEtSessionMA11MA13(t *testing.T) {
	contenu, err := os.ReadFile(FichierDuRealm)
	if err != nil {
		t.Fatalf("lecture du realm : %v", err)
	}
	var realm realmLu
	if err := json.Unmarshal(contenu, &realm); err != nil {
		t.Fatalf("realm illisible : %v", err)
	}
	if realm.PasswordPolicy != politiqueMA13 {
		t.Fatalf("passwordPolicy %q, attendu %q (ES-09, MA13)", realm.PasswordPolicy, politiqueMA13)
	}
	if realm.SsoSessionMaxLifespan != sessionMaximaleMA11 {
		t.Fatalf("ssoSessionMaxLifespan %d, attendu %d (MA11)", realm.SsoSessionMaxLifespan, sessionMaximaleMA11)
	}
	if bytes.Contains(contenu, []byte("localhost")) {
		t.Fatalf("le realm de l'image ne doit citer aucune adresse locale : origines locales par %s et %s", VariableDomaine, VariableOrigineDev)
	}
}

func TestMotsDePasseInterditsEnMinuscules(t *testing.T) {
	fichier, err := os.Open(FichierDesInterdits)
	if err != nil {
		t.Fatalf("liste des mots de passe interdits : %v", err)
	}
	defer func() { _ = fichier.Close() }()
	lignes := 0
	lecteur := bufio.NewScanner(fichier)
	for lecteur.Scan() {
		ligne := lecteur.Text()
		if ligne == "" || ligne != strings.ToLower(strings.TrimSpace(ligne)) {
			t.Fatalf("ligne %d %q : une entrée en minuscules par ligne, sans espace", lignes+1, ligne)
		}
		lignes++
	}
	if err := lecteur.Err(); err != nil {
		t.Fatalf("lecture : %v", err)
	}
	if lignes == 0 {
		t.Fatalf("liste vide")
	}
}

func (s *scenarioDuRealm) politiqueDeMotDePasseAppliquee(t *testing.T) {
	refus := []struct{ cas, nom, secret string }{
		{"trop court", "refus-politique-court", "Ab3-court"},
		{"liste interdite", "refus-politique-liste", "MotDePasse123"},
		{"nom du compte", "refus-politique-nom", "refus-politique-nom"},
	}
	for _, r := range refus {
		corps, err := json.Marshal(map[string]any{
			"username":    r.nom,
			"enabled":     true,
			"email":       r.nom + "@collector.test",
			"credentials": []map[string]any{{"type": "password", "value": r.secret, "temporary": false}},
		})
		if err != nil {
			t.Fatalf("%s : %v", r.cas, err)
		}
		s.kc.envoyer(t, http.MethodPost, cheminAdminDuRealm+"/users", "application/json", bytes.NewReader(corps), s.kc.jetonAdmin, http.StatusBadRequest, nil)
	}
}

func (s *scenarioDuRealm) sessionEtRedirectionsDuSite(t *testing.T) {
	var realm realmLu
	s.kc.envoyer(t, http.MethodGet, cheminAdminDuRealm, "", nil, s.kc.jetonAdmin, http.StatusOK, &realm)
	if realm.SsoSessionMaxLifespan != sessionMaximaleMA11 || realm.PasswordPolicy != politiqueMA13 {
		t.Fatalf("realm importé : session %d, politique %q", realm.SsoSessionMaxLifespan, realm.PasswordPolicy)
	}
	var clients []struct {
		RedirectUris []string `json:"redirectUris"`
		WebOrigins   []string `json:"webOrigins"`
	}
	s.kc.envoyer(t, http.MethodGet, cheminAdminDuRealm+"/clients?clientId="+ClientDuSite, "", nil, s.kc.jetonAdmin, http.StatusOK, &clients)
	if len(clients) != 1 {
		t.Fatalf("client %s : %d trouvé(s)", ClientDuSite, len(clients))
	}
	attendues := []string{"https://" + domaineDeProduction + "/rappel", redirectionDuSite}
	obtenues := slices.Sorted(slices.Values(clients[0].RedirectUris))
	if !slices.Equal(obtenues, slices.Sorted(slices.Values(attendues))) {
		t.Fatalf("redirections %v, attendu %v (emplacements %s et %s substitués)", obtenues, attendues, VariableDomaine, VariableOrigineDev)
	}
	if !slices.Contains(clients[0].WebOrigins, origineDuSite) {
		t.Fatalf("origines %v sans %s", clients[0].WebOrigins, origineDuSite)
	}
}
