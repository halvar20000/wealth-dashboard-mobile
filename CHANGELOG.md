# Was ist neu

Eine Datei für beide Apps: Android und iOS zeigen sie unter
Einstellungen → „Was ist neu“, und ein Tag schreibt den Abschnitt
seiner Version als „What to Test“ in TestFlight und in das GitHub-Release.

So wird sie gepflegt: Wer etwas ändert, das man in der App sieht,
schreibt eine Zeile unter die oberste Version, im selben Pull Request.
Die oberste Version ist immer die nächste, die getaggt wird; nach dem
Tag kommt darüber eine neue. Eine Überschrift ist `## 1.2.3`, jeder
Eintrag eine Zeile mit `- `. Text vor der ersten Überschrift zeigen die
Apps nicht.

## 1.2.15
- Einstellungen → Bankabgleich: zeigt den Stand jeder Bank- und Depotverbindung, gleicht mit einem Knopf alle Konten ab und zeigt dabei Fortschritt und Ergebnis je Konto (braucht Dashboard 0.84.0; mit einem älteren gibt es nur den Stand der Banken).
- Ist eine Bank-Einwilligung vorbei oder läuft sie bald ab, führt „… neu verbinden“ direkt zum Konto auf dem Dashboard.
- Übersicht: Läuft eine Bankverbindung nicht mehr, steht das jetzt oben; ein Tipp öffnet den Bankabgleich.

## 1.2.14
- Einstellungen: Zahlenformat wählbar. „Wie das Handy“ (wie bisher), 1.234,56, 1,234.56, 1 234,56 oder 1’234.56. Gilt für Beträge und Prozente in der App und im Widget, unabhängig von der Sprache des Handys.

## 1.2.13
- Einordnen: Ein Tipp auf die Karte öffnet wieder direkt die Auswahl. Die Details der Buchung gibt es über den kleinen Knopf „Details“ oben rechts auf der Karte; dort steht der Buchungstext vollständig.

## 1.2.12
- Einordnen: Ein Tipp auf die Karte zeigt alle Details der Buchung (ganzer Buchungstext, Gegenpartei, Konto, Art, Vorschlag); „Auswählen“ führt von dort weiter.
- „Als Regel merken“ ist beim Einordnen jetzt standardmäßig aus, auch beim Wischen nach rechts: Eine Regel entsteht nur noch, wenn du den Schalter bewusst einschaltest.

## 1.2.11
- Buchungslisten zeigen bei Kartenzahlungen den Händler als Hauptzeile; der Buchungstext der Bank („VISA Debitkartenumsatz vom …“) steht klein darunter. Gilt auch für die Karten beim Zuordnen.

## 1.2.10
- Übersicht: Ein Tipp auf einen Zeitraum (1 T, 1 W, 1 M …) zeigt den Graph darüber über genau diesen Zeitraum.
- In die Graphen lässt sich mit zwei Fingern hineinzoomen, nur auf der Zeitachse; „Alles zeigen“ holt den ganzen Zeitraum zurück.
- Portfolio: Zeiträume von 1 Tag bis Start, und Gewinn und Rendite jeder Position und der Summe gelten für den gewählten Zeitraum (braucht Dashboard 0.80.0).

## 1.2.9
- Beträge sehen überall gleich aus: immer mit Cent, z. B. 3.300,00 € statt 3.300 € neben 200,30 €.

## 1.2.8
- Jede Buchung lässt sich antippen: Die Detailseite zeigt alles zum Eintrag, man kann sie direkt kategorisieren und Beschreibung, Gegenpartei, Datum und Betrag korrigieren — unter Portfolio → Konto, in den Buchungen einer Cashflow-Kategorie und unter Cashflow → Alle Buchungen.
- Einstellungen → Kategorien: Kategorien anlegen, umbenennen, umfärben, als Ausgabe/Einnahme einordnen und löschen (braucht Dashboard 0.79.2).
- Portfolio → Konten: nach Kontoart gruppiert, jede Gruppe mit ihrer Summe — die Depots mit ihrer Gesamtsumme — und oben alle Konten zusammen.

## 1.2.7
- Die Einstellungen zeigen die Version der App und, unter „Was ist neu“, was sich in jeder Version geändert hat.
- Cashflow: Ein Tipp auf eine Kategorie zeigt die Buchungen dahinter — bei den Ausgaben wie bei den Einnahmen.
