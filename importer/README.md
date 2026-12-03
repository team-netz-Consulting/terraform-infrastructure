# Services-Importer

Für Windows und Linux steht auch ein [grafischer JSON-Editor](ServicesEditor/README.md)
mit Service-Liste, Detailmasken und Prüfung gegen das Schema zur Verfügung.

Python 3.9 oder neuer; keine zusätzlichen Pakete erforderlich. Eingaben werden
anhand der Regeln des mitgelieferten `services.schema.json` geprüft.

Aus dem Repository-Verzeichnis zunächst einen Probelauf starten:

```bash
python3 importer/import_services.py importer/services.example.json \
  --site wi --local-ip 192.168.101.x --remote-ip 192.168.102.x --dry-run
```

Zum Schreiben `--dry-run` weglassen. Standardziel ist
`environments/ns-test/terraform.tfvars`, unabhängig vom Arbeitsverzeichnis.
Ein anderes bestehendes Ziel lässt sich mit `--output PFAD` wählen.

Für MZ werden die Netze vertauscht:

```bash
python3 importer/import_services.py daten.json \
  --site mz --local-ip 192.168.102.0/24 --remote-ip 192.168.101.0/24 --dry-run
```

- `--site` bestimmt `local_site`, den jeweils anderen Standort als `remote_site`
  und die Auswahl von `cs_vip_wi` bzw. `cs_vip_mz` für Terraform `cs_vip`.
  Abweichende Standortangaben aus JSON werden mit einer Info überschrieben.
- `--local-ip` und `--remote-ip` bestimmen die Member-Zuordnung. Unterstützt
  werden IPv4-CIDR-Netze sowie abschließende `x`- oder `*`-Oktette (Sternmuster
  in der Shell in Anführungszeichen setzen). Auch `--local_ip` und
  `--remote_ip` werden akzeptiert. Die Bereiche dürfen sich nicht überschneiden.
- Neue Services werden im bestehenden `cs_services`-Block ergänzt. Gleichnamige
  Services werden vollständig mit der JSON-Konfiguration aktualisiert (einschließlich
  ihrer Portgruppen und Member). Services, die nicht in der JSON-Datei stehen,
  bleiben mit ihrer Formatierung und ihren Kommentaren erhalten. Auch alle
  anderen Variablen bleiben unverändert. Ergänzungen und Aktualisierungen werden
  einzeln ausgegeben. Bei einem vorhandenen, geänderten Service erscheint eine
  Warnung sowie ein zeilenweiser Vergleich: `-` zeigt den bisherigen, `+` den
  neuen Inhalt (auch Ports, Portgruppen und Member). Formatierungsänderungen
  sind ebenfalls sichtbar. Diese Änderungsvorschau erscheint auch bei
  `--dry-run`; erst nach erfolgreichem Schreiben wird die Übernahme bestätigt.
  Unveränderte Services werden entsprechend gemeldet, ohne Vergleichsausgabe.
  Der Importer führt Terraform selbst nicht aus.
- Vor Änderungen entsteht eine datierte `.bak`-Datei neben dem Ziel, mit dessen
  Dateirechten. Anschließend wird die Zieldatei atomar ersetzt. Sicherungen
  enthalten auch die übrigen tfvars-Einstellungen einschließlich Zugangsdaten.
  Bei identischem Ergebnis erfolgt kein erneutes Schreiben.
- Unbekannte IPs, ungültige Eingaben, mehrfach vergebene Ports innerhalb eines
  Services, widersprüchliche IPs für denselben Servernamen oder fehlende lokale
  Mitglieder führen zum Abbruch ohne Änderung der Zieldatei (Exitcode 1).
- Identische Member innerhalb einer Portgruppe werden mit Warnung dedupliziert.
  Fehlende Remote-Member und mehrfach verwendete CS-VIPs erzeugen Warnungen.
- Das mitgelieferte Beispiel funktioniert für WI. Für MZ fehlen in den jeweiligen
  `portgroup002` lokale Mitglieder. Mit `--override_lokalcheck` (alternativ
  `--override-lokalcheck`) werden in solchen Portgruppen alle vorhandenen
  Remote-Member als lokale Mitglieder verwendet und aus `remote_members`
  entfernt. Die Übernahme erzeugt eine Warnung. Portgruppen mit lokalen
  Mitgliedern bleiben unverändert; alle anderen Prüfungen bleiben aktiv.
  Ohne diesen Schalter wird der Import weiterhin abgelehnt.
  Bei direktem Funktionsaufruf: `convert(..., override_lokalcheck=True)`.
- Das Ziel muss einen literalen `cs_services = { ... }`-Block enthalten. Heredocs
  im Ziel werden nicht unterstützt und führen zum Abbruch.
- Infos und Warnungen stehen auf stderr, die Vorschau des zusammengeführten Services-Blocks auf
  stdout. Die übrigen Einstellungen werden nicht ausgegeben. Exitcode 0 bedeutet
  Erfolg, auch bei Warnungen; CLI-Fehler liefern Exitcode 2.

Tests:

```bash
python3 -m unittest discover -s importer -p 'test_*.py'
```

## Monitore (Importer 1.3.0)

Der optionale Service-Block `monitoring` beschreibt gemeinsame Monitore für alle
Ports aller Portgruppen. Innerhalb einer Portgruppe überschreibt
`monitoring_by_port.<Port>` diesen Standard vollständig – Monitorliste und
`success_policy`. Ohne Override wird geerbt; ohne Service-Standard müssen bei
aktiviertem Monitoring alle Ports einzeln in ihrer Gruppe abgedeckt sein.
`monitoring_by_port: {}` überschreibt nichts. Leere Listen und fremde Ports sind
Fehler. Die bisherige `mode`-Eigenschaft entfällt.

Mehrere TCP-, HTTP- oder HTTP-ECV-Monitore sind möglich. Das aktive Schema enthält
die typabhängigen Parameter. Der Importer setzt Standards, prüft die gruppenbezogene
Portzuordnung und `Timeout < Intervall` und überträgt Standards und Overrides
unvermischt in die Service-/Portgruppen-Blöcke. Die Eingabe wird nicht verändert.

Diese tfvars-Struktur benötigt die neue [Vorlage `example/service-mon`](../example/service-mon/README.md).
Die bestehende Vorlage `example/vserver` unterstützt den neuen `monitoring`-Block
nicht. Daher beim Import das `--output` explizit auf die neue Vorlage oder eine
daraus abgeleitete Umgebung setzen. Ohne jegliche Monitoring-Konfiguration bleibt
die Ausgabe kompatibel zum bisherigen Schema.

Die globale Deduplizierung sowie Namensbildung und Monitor-Bindings übernimmt
Terraform. Gleiche Konfigurationen benötigen auch bei verschiedenen lokalen
Monitor-IDs nur ein ADC-Objekt. Die endgültigen Namen werden noch abgestimmt;
zunächst sind stabile technische Namen mit separaten Overrides implementiert.

Beispiele und ausführliche Regeln stehen in der README der neuen Vorlage.

Ein Monitor kann mit `{ "existing_monitor": "mon_xy" }` auf ein vorhandenes
ADC-Objekt verweisen. Der Importer übernimmt diese Referenz unverändert und setzt
keine Definitionsparameter ein. Der Name muss auf dem ADC bereits existieren.
Neue Definitionen und Referenzen dürfen in derselben Liste vorkommen; Terraform
verwaltet bei Referenzen ausschließlich die Bindings. Ein Beispiel steht in
`example/service-mon/services.existing.example.json`.
