# Service-Monitor-Beispiel 1.2.0

## Eingabe und Import

- `services.example.json`: JSON mit Service-Standard und Portgruppen-Overrides, einschließlich TCP,
  HTTP und HTTP-ECV.
- `terraform.tfvars`: daraus erzeugte WI-Konfiguration mit Dokumentationsadressen.
- `monitoring.tf`: Normalisierung, Deduplizierung, Prüfung und Monitorobjekte.
- `monitors.tf`: bisherige zentrale Monitore plus lokale und Remote-Bindings.

`monitoring` befindet sich am Service, in `cs_services` und auch in `lb_services`.
Es beschreibt den Standard für alle Ports aller Portgruppen. Ein Port kann ihn in
seiner eigenen Gruppe über `monitoring_by_port` vollständig überschreiben:

```hcl
monitoring = {
  success_policy = "any"
  monitors = { tcp = { type = "TCP" } }
}
portgroups = {
  portgroup001 = {
    ports = [443, 8443]
    monitoring_by_port = {
      "443" = {
        success_policy = "all"
        monitors = {
          health = {
            type = "HTTP"
            secure = true
            http_request = "GET /health"
            response_codes = [200]
          }
        }
      }
    }
    # local_members und remote_members wie bisher ergänzen.
  }
}
```

Port 443 verwendet ausschließlich seine HTTP-Prüfung mit `all`; Port 8443 erbt den
TCP-Standard mit `any`. Ein Override ersetzt **die komplette Liste und die Policy**,
es erfolgt keine Zusammenführung. Fehlt `success_policy` im Override, gilt dort
der Standard `all`, unabhängig von der Policy des Services.

Ohne Service-Standard müssen bei aktiviertem Monitoring alle Ports in jeder Gruppe
über `monitoring_by_port` vollständig abgedeckt sein. Fremde Ports sowie leere
Monitorlisten werden abgelehnt. Eine leere Override-Map `{}` ist zulässig und
überschreibt nichts. Ohne Standard und ohne Overrides bleibt das bisherige
Verhalten erhalten. Die ehemalige `mode`-Eigenschaft entfällt; alte JSON-Eingaben
mit `mode` müssen in diese Struktur übertragen werden.

Lokale und entfernte Servicegroups verwenden die gleichen Monitorobjekte.
Ohne `destination_port` prüft ein Monitor den Port des jeweiligen Mitglieds.
TLS ist bei HTTP/HTTP-ECV explizit mit `secure = true` einzuschalten.

JSON-Import, aus dem Repository-Verzeichnis:

```bash
python3 importer/import_services.py example/service-mon/services.example.json \
  --site wi --local-ip 198.51.100.0/24 --remote-ip 203.0.113.0/24 \
  --output example/service-mon/terraform.tfvars --dry-run
```

Nach Prüfung zum Schreiben `--dry-run` weglassen. Der Importer verändert hier
nur den `cs_services`-Block. Die vollständige Syntax steht in
[importer/services.schema.json](../../importer/services.schema.json).

## Schema und weitere JSON-Beispiele

Die Dokumentation des Monitor-Schemas und seiner Terraform-Verwendung ist hier
zusammengeführt. Die ergänzenden Schema- und Beispieldateien liegen weiterhin unter
`importer/proposals/monitors`:

- [Monitor-Schema](../../importer/proposals/monitors/services.monitors.schema.json)
- [Gemeinsamer Standard für alle Ports](../../importer/proposals/monitors/services.shared.example.json)
- [Portgruppen-Overrides ohne gemeinsamen Standard](../../importer/proposals/monitors/services.per-port.example.json)
- [Vorhandener Monitor und neue Definition](../../importer/proposals/monitors/services.existing.example.json)
- [Standard und Overrides in dieser Terraform-Vorlage](services.example.json)

Die JSON-Pfade sind `services.<Name>.monitoring` für den gemeinsamen Standard und
`services.<Name>.portgroups.<Gruppe>.monitoring_by_port.<Port>` für einen Override.
Die NetScaler-Bezeichnungen und Parameter beschreibt die
[Monitor-Dokumentation](https://docs.netscaler.com/us/en/citrix-adc/current-release/load-balancing/load-balancing-builtin-monitors/monitor-tcp.html).

## Bereits vorhandene Monitore verwenden

Ein Eintrag kann statt einer Definition ausschließlich `existing_monitor` enthalten:

```json
"monitoring": {
  "success_policy": "all",
  "monitors": {
    "vorhandener_check": { "existing_monitor": "mon_xy" },
    "tcp_check": { "type": "TCP" }
  }
}
```

Das funktioniert sowohl im Service-Standard als auch in einem
`monitoring_by_port.<Port>`-Override. Vollständiges JSON:
[services.existing.example.json](services.existing.example.json).

`mon_xy` muss auf dem Ziel-ADC bereits vorhanden sein. Terraform erstellt nur die
lokalen und gegebenenfalls Remote-Bindings; es legt für diese Referenz kein
Monitorobjekt an und importiert, ändert oder löscht den Monitor nicht. Eine
Existenzprüfung per separatem Datenabruf erfolgt nicht: Fehlt der Monitor, meldet
der ADC den Fehler beim Anlegen des Bindings.

Eine Referenz darf keine weiteren Definitionsparameter wie `type`, Intervall,
Timeout oder Header enthalten. Bestehende Monitore werden anhand ihres Namens in exakter Schreibweise
dedupliziert, einschließlich Alias-Duplikaten innerhalb einer
Liste. Referenzen und neue Definitionen dürfen gemeinsam verwendet werden.
`all`/`any` berücksichtigt die eindeutigen Referenzen und Definitionen zusammen,
mit Gewicht 1 pro Binding.

Die referenzierten Namen dürfen nicht zugleich in der zentralen `monitors`-Map
oder unter den generierten Monitornamen dieser Vorlage verwaltet werden. Solche
Kollisionen werden abgelehnt, damit die Zuständigkeit eindeutig bleibt.
`monitor_inventory.existing_names` zeigt die tatsächlich verwendeten Referenzen;
`unique_existing_monitors` zählt die eindeutigen Namen. `unique_monitors` bleibt
die Anzahl der generierten Monitorobjekte.

## Identität und Deduplizierung

Die Identität eines generierten Monitors ist der volle SHA-256-Hash seiner
**normalisierten wirksamen Konfiguration**. Gleiche Definitionen werden über
CS-/LB-Services, Portgruppen, Ports und Standorte hinweg zusammengeführt.
Monitor-IDs aus JSON dienen als lokale Aliase und erzeugen keine zusätzlichen
ADC-Objekte. Auch mehrfache Aliase für denselben Monitor ergeben pro Servicegroup
nur ein Binding.

Zur Normalisierung gehören die Standards (Intervall 5 s, Timeout 3 s,
Wiederholungen 3, HTTP-TLS aus), die Sortierung der Antwortcodes sowie die
Schreibweise und Reihenfolge von HTTP-Headernamen. Gleiche Headernamen mit
unterschiedlicher Groß-/Kleinschreibung innerhalb eines Monitors werden abgelehnt.
Unterschiedliche URLs, erwartete Inhalte, Zielports, TLS-Einstellungen oder Zeiten
ergeben unterschiedliche Monitorobjekte. Ein fehlender Zielport bleibt dynamisch;
es wird nicht für jeden Service-Port ein separater Monitor angelegt.

Der volle Hash ist der stabile Terraform-Instanzschlüssel. Dadurch beeinflussen
Alias- oder Service-Umbenennungen die Identität nicht. Änderungen an der wirksamen
Konfiguration erzeugen dagegen einen anderen Monitor. Nicht mehr referenzierte,
von diesem Beispiel verwaltete Monitorobjekte werden durch Terraform entfernt.

## Noch offene Namenskonvention

Vorläufige Namen: `mon_<typ>_<16-stelliger Hash>`.

Die Namensbildung ist von der Deduplizierung getrennt:

```hcl
monitor_name_prefix = "mon"
monitor_name_overrides = {
  # "<vollständiger Konfigurations-Hash>" = "<abgestimmter ADC-Monitorname>"
}
```

`terraform output monitor_inventory` liefert die Hash-zu-Name-Zuordnung. Nach
Abstimmung kann beispielsweise ein Service-bezogener Name per Override eingetragen
werden. Ein global wiederverwendeter Monitor hat dabei **einen gemeinsamen Namen**,
auch wenn er mehreren Services gehört. Eine automatische Wahl anhand des ersten
Services würde beim Hinzufügen/Entfernen von Services zu unerwünschten Umbenennungen
führen und wird deshalb vermieden. Namensänderungen können einen Austausch des
ADC-Objekts auslösen und müssen im Plan geprüft werden.

Kollisionen zwischen verschiedenen Konfigurationen oder mit der alten zentralen
`monitors`-Map, ungültige Namen und Overrides unbekannter Hashes werden vor einem
Apply abgelehnt. Gleicher Name bei unterschiedlichen Parametern ist kein erlaubtes
Deduplizierungsverfahren.

## Mehrere Prüfungen und Kompatibilität

- `success_policy = "all"` (Standard): Gewicht 1 pro eindeutigem Monitor, Schwellwert
  gleich der Anzahl der eindeutigen Monitorbindungen an diesem Port.
- `success_policy = "any"`: Gewicht 1 und Schwellwert 1.
- Der Schwellwert wird nach der Deduplizierung berechnet.
- Ohne Remote-Mitglieder entstehen keine Remote-Monitorbindungen.
- Bestehende `monitors`-Listen und die zentrale `monitors`-Map bleiben als bisheriger
  Modus nutzbar. Sie werden pro Service nicht mit `monitoring` gemischt.
- Ohne `monitoring` wird kein neuer Schwellwert erzwungen; bestehendes Verhalten
  und die bisherigen expliziten Monitorbindungen bleiben erhalten.

Die Prüfungen sind harte Terraform-Preconditions, keine lediglich warnenden Checks.
Zusätzlich werden die Vererbungs-/Portzuordnung, typabhängige Parameter, Namen, Zahlen,
Header und `Timeout < Intervall` im Importer bzw. in Terraform geprüft.

## Lokale Prüfung

Terraform >= 1.9.0 und `citrix/citrixadc ~> 2.1`:

```bash
terraform -chdir=example/service-mon init -backend=false
terraform -chdir=example/service-mon fmt -check -recursive
terraform -chdir=example/service-mon validate
terraform -chdir=example/service-mon test
python3 -m unittest discover -s importer -p 'test_*.py'
```

Die Terraform-Tests verwenden einen Mock-Provider und führen keine ADC-Aufrufe aus.
Sie prüfen unter anderem globale Deduplizierung, Aliase, Standards, Header-/Code-
Normalisierung, abweichende Parameter, Zielports, Namens-Overrides, Kollisionen,
Schwellwerte, Remote-Mitglieder und den bisherigen Monitormodus.

Für einen echten Plan sind Zugangsdaten über `TF_VAR_netscaler_endpoint`,
`TF_VAR_netscaler_username` und `TF_VAR_netscaler_password` zu setzen. In diesem
Beispiel stehen keine Anmeldedaten. Die ausgelieferten Adressen sind Beispiele und
müssen angepasst werden. Das Verhalten der ADC-Standardmonitorbindungen und des
gewünschten Schwellwerts ist vor Produktivnutzung am Zielgerät zu prüfen.
Es wurde kein Apply ausgeführt.

`imports.tf` und `moved.tf` wurden aus der Vorlage übernommen. Der auskommentierte
Recovery-Import berücksichtigt auch die generierten Monitore; diese Recovery-
Blöcke nicht für eine Neuanlage aktivieren.

## Versionshistorie

- **1.2.0 (2026-11-19):** `existing_monitor` als reine Referenz, gemischte Listen,
  Deduplizierung nach Name und Kollisionsprüfung mit verwalteten Monitoren.

- **1.1.0 (2026-11-19):** Service-Standard und vollständige Portgruppen-Overrides
  mit `monitoring_by_port`; `mode` entfernt. Vererbung, Abdeckung und Ersetzung getestet.

- **1.0.0 (2026-11-19):** Kopie von `vserver`, gemeinsames/portspezifisches
  Monitoring, globale Konfigurations-Deduplizierung, Namens-Overrides und Mock-Tests.
