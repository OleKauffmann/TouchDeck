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
- Ein Plugin passt nur zur `Schnittstelle` der App, gegen deren `Kit` es gebaut wurde. Nach einer Änderung neu bauen.

**Achtung:** Ein Plugin läuft mit allen Rechten von TouchDeck. Nur Plugins laden, deren Herkunft Du kennst.
