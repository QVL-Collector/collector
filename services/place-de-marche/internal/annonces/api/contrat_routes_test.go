package api

import (
	"go/ast"
	"go/parser"
	gotoken "go/token"
	"go/types"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"regexp"
	"slices"
	"strconv"
	"strings"
	"testing"

	"github.com/getkin/kin-openapi/openapi3"
)

const contratPublic = "../../../../../contracts/api/place-de-marche/v1.openapi.yaml"

var parametreDeChemin = regexp.MustCompile(`\{[^}]+\}`)

type authentificateurNeutre struct{}

func (authentificateurNeutre) Authenticate(_ *slog.Logger, next http.Handler) http.Handler {
	return next
}

type limiteurNeutre struct{}

func (limiteurNeutre) Limit(next http.Handler) http.Handler {
	return next
}

func routesDuContrat(t *testing.T) []string {
	t.Helper()
	contrat, err := openapi3.NewLoader().LoadFromFile(filepath.FromSlash(contratPublic))
	if err != nil {
		t.Fatalf("chargement du contrat : %v", err)
	}
	if err := contrat.Validate(t.Context()); err != nil {
		t.Fatalf("contrat invalide : %v", err)
	}
	if len(contrat.Servers) != 1 || contrat.Servers[0].URL != basePath {
		t.Fatalf("le contrat doit déclarer le seul serveur %s", basePath)
	}
	var routes []string
	for chemin, element := range contrat.Paths.Map() {
		for methode := range element.Operations() {
			routes = append(routes, methode+" "+basePath+chemin)
		}
	}
	slices.Sort(routes)
	return routes
}

func fichiersDuPaquet(t *testing.T) []*ast.File {
	t.Helper()
	noms, err := filepath.Glob("*.go")
	if err != nil {
		t.Fatalf("liste des sources : %v", err)
	}
	ensemble := gotoken.NewFileSet()
	var fichiers []*ast.File
	for _, nom := range noms {
		if strings.HasSuffix(nom, "_test.go") {
			continue
		}
		fichier, err := parser.ParseFile(ensemble, nom, nil, 0)
		if err != nil {
			t.Fatalf("analyse de %s : %v", nom, err)
		}
		fichiers = append(fichiers, fichier)
	}
	return fichiers
}

func expressionsDesConstantes(fichiers []*ast.File) map[string]ast.Expr {
	constantes := map[string]ast.Expr{}
	for _, fichier := range fichiers {
		for _, declaration := range fichier.Decls {
			groupe, ok := declaration.(*ast.GenDecl)
			if ok && groupe.Tok == gotoken.CONST {
				retenirLesConstantes(groupe, constantes)
			}
		}
	}
	return constantes
}

func retenirLesConstantes(groupe *ast.GenDecl, constantes map[string]ast.Expr) {
	for _, spec := range groupe.Specs {
		valeurs := spec.(*ast.ValueSpec)
		for i, nom := range valeurs.Names {
			if i < len(valeurs.Values) {
				constantes[nom.Name] = valeurs.Values[i]
			}
		}
	}
}

func texteConstant(expression ast.Expr, constantes map[string]ast.Expr) (string, bool) {
	switch e := expression.(type) {
	case *ast.BasicLit:
		if e.Kind != gotoken.STRING {
			return "", false
		}
		texte, err := strconv.Unquote(e.Value)
		return texte, err == nil
	case *ast.Ident:
		valeur, connue := constantes[e.Name]
		if !connue {
			return "", false
		}
		return texteConstant(valeur, constantes)
	case *ast.ParenExpr:
		return texteConstant(e.X, constantes)
	case *ast.BinaryExpr:
		if e.Op != gotoken.ADD {
			return "", false
		}
		gauche, okGauche := texteConstant(e.X, constantes)
		droite, okDroite := texteConstant(e.Y, constantes)
		return gauche + droite, okGauche && okDroite
	default:
		return "", false
	}
}

func appelDeRoutage(noeud ast.Node) (*ast.CallExpr, bool) {
	appel, ok := noeud.(*ast.CallExpr)
	if !ok || len(appel.Args) == 0 {
		return nil, false
	}
	selection, ok := appel.Fun.(*ast.SelectorExpr)
	if !ok || (selection.Sel.Name != "Handle" && selection.Sel.Name != "HandleFunc") {
		return nil, false
	}
	recepteur, ok := selection.X.(*ast.Ident)
	return appel, ok && recepteur.Name == "mux"
}

func routesEnregistrees(t *testing.T) []string {
	t.Helper()
	fichiers := fichiersDuPaquet(t)
	constantes := expressionsDesConstantes(fichiers)
	var motifs []string
	for _, fichier := range fichiers {
		ast.Inspect(fichier, func(noeud ast.Node) bool {
			appel, ok := appelDeRoutage(noeud)
			if !ok {
				return true
			}
			motif, evalue := texteConstant(appel.Args[0], constantes)
			if !evalue {
				t.Fatalf("motif de route non constant : %s", types.ExprString(appel.Args[0]))
			}
			motifs = append(motifs, motif)
			return true
		})
	}
	return routesSousLaBase(t, motifs)
}

func routesSousLaBase(t *testing.T, motifs []string) []string {
	t.Helper()
	var routes []string
	for _, motif := range motifs {
		if motif == "/" {
			continue
		}
		methode, chemin, avecMethode := strings.Cut(motif, " ")
		if !avecMethode || methode == "" || !strings.HasPrefix(chemin, basePath+"/") {
			t.Errorf("route %q hors de %s ou sans méthode", motif, basePath)
			continue
		}
		routes = append(routes, motif)
	}
	slices.Sort(routes)
	return routes
}

func TestUS009RoutesDuRouteurEtDuContratIdentiques(t *testing.T) {
	contrat := routesDuContrat(t)
	code := routesEnregistrees(t)
	for _, route := range code {
		if !slices.Contains(contrat, route) {
			t.Errorf("route servie absente du contrat : %s", route)
		}
	}
	for _, route := range contrat {
		if !slices.Contains(code, route) {
			t.Errorf("route du contrat non servie : %s", route)
		}
	}
	if len(code) == 0 {
		t.Fatal("aucune route enregistrée trouvée")
	}
}

func TestUS009RoutesDuContratAiguilleesVersLeurMotif(t *testing.T) {
	mux := http.NewServeMux()
	Register(mux, nil, PhotoRoutes{}, authentificateurNeutre{}, limiteurNeutre{}, slog.New(slog.DiscardHandler))
	for _, route := range routesDuContrat(t) {
		methode, chemin, _ := strings.Cut(route, " ")
		requete := httptest.NewRequest(methode, parametreDeChemin.ReplaceAllString(chemin, "x"), nil)
		if _, motif := mux.Handler(requete); motif != route {
			t.Errorf("%s aiguillée vers %q", route, motif)
		}
	}
}
