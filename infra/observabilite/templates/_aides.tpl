{{- define "observabilite.etiquettes" -}}
app.kubernetes.io/part-of: collector
app.kubernetes.io/component: observabilite
app.kubernetes.io/managed-by: {{ .Release.Service }}
helm.sh/chart: {{ printf "%s-%s" .Chart.Name .Chart.Version | replace "+" "_" | trunc 63 | trimSuffix "-" }}
{{- end -}}
