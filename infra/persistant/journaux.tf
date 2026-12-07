resource "aws_cloudwatch_log_group" "app" {
  name              = "/collector/app"
  retention_in_days = var.retention_journaux_app
}

resource "aws_cloudwatch_log_group" "audit" {
  name              = "/collector/audit"
  retention_in_days = var.retention_journaux_audit

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_cloudwatch_query_definition" "parcours_correlation" {
  name            = "collector/parcours-par-correlation"
  log_group_names = [aws_cloudwatch_log_group.app.name, aws_cloudwatch_log_group.audit.name]
  query_string    = <<-REQUETE
    fields @timestamp, origine, groupe, journal.level, journal.event, journal.msg, journal.trace_id
    | filter journal.correlation_id = "REMPLACER-PAR-L-IDENTIFIANT"
    | sort @timestamp asc
    | limit 500
  REQUETE
}

resource "aws_cloudwatch_query_definition" "audit_decisions" {
  name            = "collector/audit-decisions-de-controle"
  log_group_names = [aws_cloudwatch_log_group.audit.name]
  query_string    = <<-REQUETE
    fields @timestamp, @logStream, origine, journal.event, journal.article_id, journal.revision, journal.issue, journal.correlation_id
    | filter journal.audit = 1
    | sort @timestamp desc
    | limit 200
  REQUETE
}

resource "aws_cloudwatch_query_definition" "messages_ecartes" {
  name            = "collector/messages-ecartes"
  log_group_names = [aws_cloudwatch_log_group.app.name]
  query_string    = <<-REQUETE
    fields @timestamp, origine, journal.file, journal.motif, journal.message_id, journal.emetteur, journal.correlation_id
    | filter journal.event = "canal.message_ecarte"
    | sort @timestamp desc
    | limit 200
  REQUETE
}
