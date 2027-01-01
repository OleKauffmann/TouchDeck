# Beispiel-Plugin: Zähler

Vorlage für eigene TouchDeck-Plugins.

```
swift build -c release
```

Die Datei `libHalloPlugin.dylib` (Ordner: `swift build -c release --show-bin-path`) in TouchDeck unter
**Einstellungen → Plugins → Hinzufügen** wählen (`libHalloPlugin.version` daneben legen, sie nennt die Version) und TouchDeck neu starten. Danach steht „Zähler“ im Menü „+ Neu“.

- `ZaehlerDienst.swift`: Backend ohne Oberfläche.
- `Plugin.swift`: Kachel, Anmeldung und die zwei Einstiege.
- Name der Bibliothek, Einstiege und Kachelart (`beispiel.…`) auf eigene Namen ändern.
- Ein einmal gebautes Plugin läuft auch mit neueren Versionen von TouchDeck. Die Einstiege nennen die
  `Schnittstelle`, gegen die gebaut wurde (heute 7); neu bauen musst Du nur, um Neues zu nutzen.

## Was die Schnittstelle kann

Alles steht in `Kit/Sources/TouchDeckKit/Plugin.swift` und `Wirt.swift`: Kacheln mit eigener SwiftUI-Ansicht und
eigenen Einstellungen, Tasten (auch selbst gezeichnet, mit Halten, Regler und Sequenzschritten), Freigaben,
Verbindungshinweis, Auswahlfenster mit Suche und Favoriten. Wofür es noch nichts Eigenes gibt, gehen
`nachricht(_:_:)` (App an Plugin) und `Wirt.frage` (Plugin an App).
Ab Schnittstelle 7 außerdem: eigene Gesten auf Tasten, alles über dem Deck (Fenster, Regler, Felder beim
Bearbeiten, siehe `Deck.swift`), fertige Layouts und Einträge im Menü „+ Neu“. Ein großes Beispiel ist `Plugins/SQ`.

**Achtung:** Ein Plugin läuft mit allen Rechten von TouchDeck. Nur Plugins laden, deren Herkunft Du kennst.

Ab Schnittstelle 8 kann ein Plugin als Sammel-Plugin mehrere Teile mitbringen (`teile`); jeder hat eigene Kennung, eigenen Schalter und eigene Einstellungen.
