# Contesto AI e handoff per VS Code

## Scopo

Questo file trasferisce a un'altra IA il contesto tecnico e operativo del progetto **PoEPriceCheck**, senza assumere che la conversazione precedente sia disponibile.

Lo screenshot allegato alla richiesta mostra un errore del provider del modello («limite di frequenza di utilizzo»): non è un file di progetto e non indica un errore del codice Swift.

## Repository e delivery

- Repository GitHub: `conigliodigiada/PoEPriceCheck`.
- Remote upstream osservato: `FuzzySideUp/PoEPriceCheck`.
- Branch di lavoro: `custom/stat-filtri`.
- Pull request esistente: https://github.com/conigliodigiada/PoEPriceCheck/pull/1
- Aggiornare la PR #1 esistente; non creare repository o PR sostitutivi.
- Clone della sandbox: `/workspace/github__conigliodigiada__PoEPriceCheck`.
- Clone locale previsto sul Mac: `~/PoEPriceCheck`.

## Obiettivo del progetto

Creare un price checker standalone per macOS per **Path of Exile 1** e **Path of Exile 2**, utilizzabile mentre il gioco gira tramite **NVIDIA GeForce NOW**.

Con GeForce NOW il clipboard di gioco non raggiunge il Mac. L'app legge quindi il tooltip dell'item dallo schermo con ScreenCaptureKit e Apple Vision OCR, lo parsifica, costruisce una query verso il trade ufficiale e mostra i prezzi poe.ninja/trade in un pannello SwiftUI flottante.

L'obiettivo di funzionalità è simile a Exiled Exchange 2, ma limitato a ciò che è ottenibile da tooltip visibili e API pubbliche. Non è un bridge per clipboard Windows: non deve inserire tasti, cliccare nel gioco, automatizzare inviti o leggere log privati.

## Stato Git e verifica

- Checkpoint di partenza per questo handoff: `bf7f033` (`Reorder defaulted initializer parameters`).
- Branch: `custom/stat-filtri`.
- Il presente file viene pubblicato con un commit di handoff separato. Le modifiche WIP dello storico prezzi non sono incluse in quel commit.
- Vedere `git log --oneline -5` per gli hash dei commit pubblicati.

Verifiche note:

- L'ultimo test Swift completo green riportato dalla sessione Mac era **89 test eseguiti, 3 skippati, 0 failures**, dopo il commit `29b77d6`.
- Molti commit successivi non sono coperti da un test Swift completo.
- La sandbox Linux non può compilare Swift: `Vision`, `AppKit` e `ScreenCaptureKit` non sono disponibili. La verifica Swift va fatta sul Mac o in CI macOS.
- `python3 tools/check_data.py Data/poe1 Data/poe2` è stato usato con esito `Data OK` nei controlli della sandbox.
- CI: `macos-14` non era supportato dal runner configurato; il workflow è passato a `macos-13`, ma non risulta una run green verificata.
- Limitazioni GitHub già osservate: `gh run rerun` e alcune API Actions restituiscono `Resource not accessible by integration`; billing API restituisce 404. Non tentare di aggirarle.

## Cosa è già implementato e committato

### Parser, OCR e modello dati

- OCR con Vision e retry per frame GeForce NOW sfocati.
- Parser di tooltip PoE 1/PoE 2 con rarity, base type, item level, quality, properties, requirements e flag item.
- Conservazione di modifier metadata avanzati: kind, generation, name, tier, rank, tag e roll increment.
- Joining dei modifier multi-line, preservation dei modifier sconosciuti e item flag senza duplicarli tra i modifier sconosciuti.
- Metadati versionati per stat in `Data/<game>/stat_meta.json`, con lookup per ID completo o hash numerico.
- `better: lower`, `better: notComparable` e gestione dei bounds di trade inversion.
- Refresh dati additivo tramite `tools/refresh_data.py`, senza eliminare entry esistenti; validazione con `tools/check_data.py`.

### Filtri trade e query

- Fuzzy rare search con margin, auto-relaxation ed editor min/max per stat.
- Pseudo totals per life, mana, energy shield, resistances e attributes.
- Quality filter con regole specifiche per flask, charms, weapon e armour.
- Map tier, waystone tier, area level e unidentified tier.
- Filtri non-corrupted, exclude mirrored, exclude sanctified ed exclude fractured.
- PoE 1 links (5L/6L), perché l'OCR non vede le socket.
- Unique search per nome e base type.
- Named searches: modello `RareSearch`/`StatFilter` Codable, salvataggio JSON in Application Support e menu per salvare, caricare ed eliminare ricerche.

### Interfaccia e utility

- Pannello SwiftUI con prezzo ninja, listing trade, metadata dei modifier, unknown modifiers e OCR text.
- Header con quality, map properties, item flags, influences e technical properties.
- Link wiki/PoEDB con canonicalizzazione fuzzy dei nomi OCR.
- Pulsanti `Copy text` e `Copy link` per clipboard macOS.
- Build ad-hoc con `scripts/build_app.sh` e installazione in `~/Applications/PoEPriceCheck.app`.

## Architettura e file principali

```text
ScreenCaptureKit
  -> Vision OCR + colour/geometry classification
  -> tooltip line blocks
  -> advanced modifier metadata groups
  -> stat matcher + roll model
  -> rare/unique/item filters
  -> official trade query + poe.ninja pricing
  -> editable SwiftUI panel
```

File da leggere per primi:

- `Sources/PoECore/ItemParser.swift`: parsing tooltip e modifier.
- `Sources/PoECore/Models.swift`: `ParsedItem`, `ModLine`, `ModInfo`, `OCRLine`.
- `Sources/PoECore/GameData.swift`: dati trade, matching stat/base/unique e metadati.
- `Sources/PoECore/RareQuery.swift`: `StatFilter`, `RareSearch`, query JSON e builder.
- `Sources/PoECore/StatMeta.swift`: metadati curati per stat.
- `Sources/PoECore/Ninja.swift`: poe.ninja, cache e conversione in Divine.
- `Sources/PoECore/TradeClient.swift`: API trade, rate limit e listing.
- `Sources/PoEPriceCheck/PriceCheckController.swift`: flusso hotkey → capture → OCR → price → panel.
- `Sources/PoEPriceCheck/PanelModel.swift` e `PanelView.swift`: stato e UI del pannello.
- `Sources/PoEPriceCheck/Settings.swift`: preferenze e file locali.
- `Tests/PoECoreTests`: test XCTest.

## WIP in sospeso: local price history

Il checkpoint WIP introduce un prototipo di storico locale:

- `PriceHistoryEntry` con item, game, league, prezzo in Divine, fonte e timestamp.
- `PriceHistoryStore` JSON con limite di 200 record.
- Registrazione dei prezzi ninja e del listing trade più economico convertito in Divine.
- Sezione collapsible nel pannello con gli ultimi cinque record per item/base.
- Disattivazione della registrazione durante `renderPanel` per non modificare gli screenshot di debug.

**Questo WIP non è stato compilato o testato sul Mac. Va revisionato prima di essere considerato una feature finita.**

Al momento della scrittura di questo file le modifiche WIP sono ancora non committate nella sandbox e quindi non sono presenti sul branch pubblico. I file principali interessati sono:

- `Sources/PoECore/PriceHistory.swift` (nuovo);
- `Tests/PoECoreTests/PriceHistoryTests.swift` (nuovo);
- modifiche a `PanelModel.swift`, `PanelView.swift`, `PriceCheckController.swift`, `RenderMode.swift`, `Settings.swift`, `README.md` e `docs/EE2-PARITY-PLAN.md`.

Non dare per scontato che questi file siano presenti dopo un semplice `git pull`: serve una consegna WIP separata, se richiesta.

## Come continuare in VS Code sul Mac

1. Aprire la cartella del repository, non un singolo file:

   ```bash
   cd ~/PoEPriceCheck
   code .
   ```

2. Controllare prima lo stato locale, senza sovrascrivere lavoro esistente:

   ```bash
   git status --short --branch
   git branch --show-current
   git log --oneline -5
   ```

3. Se la working tree è pulita, aggiornare il branch della PR:

   ```bash
   git pull
   git branch --show-current   # atteso: custom/stat-filtri
   ```

   Se ci sono modifiche locali non committate, fare prima commit, stash o revisione: non usare `git pull` o `git reset --hard` ciechi.

4. Installare in VS Code l'estensione Swift ufficiale e aprire `Package.swift` come package SwiftPM.

5. Eseguire i test sul Mac:

   ```bash
   cd ~/PoEPriceCheck
   swift test --scratch-path ~/Library/Caches/PoEPriceCheck/build
   ```

6. Per il build e l'installazione:

   ```bash
   scripts/build_app.sh
   open ~/Applications/PoEPriceCheck.app
   ```

   Dopo un rebuild ad-hoc macOS può richiedere di re-grant Screen Recording e Input Monitoring.

7. Validare i dati dopo eventuali refresh:

   ```bash
   python3 tools/check_data.py Data/poe1 Data/poe2
   ```

8. Test live opzionali, solo quando richiesto:

   ```bash
   POE_LIVE=1 swift test --filter LiveTests
   ```

## Regole operative per la prossima IA

- Leggere questo file e `docs/EE2-PARITY-PLAN.md` prima di modificare il codice.
- Non presumere che i test Swift siano green: eseguire la verifica sul Mac.
- Non importare ciecamente metadati EE2: matcher, negate, roll sign e semantica trade possono differire.
- Curare i metadati in modo esplicito e versionato per PoE 1 e PoE 2.
- Stage solo i file della task con percorso esplicito; mai `git add -A` o `git add .`.
- Aggiornare la PR #1 esistente; non creare repository o PR sostitutivi.
- Non affermare che build e test siano verdi, o che la CI sia verde, senza un risultato effettivo.
- Per il delivery GitHub usare branch `custom/stat-filtri` e la PR #1.

## Lavoro residuo previsto

- Recuperare o consegnare il WIP `local price history`, revisionarlo ed eseguirne i test.
- Metadati curati `negate`/`tradeId` con test golden.
- Pseudo rules speciali: anointments, Atzoatl, mappe, fractured e reflection.
- Unique presets con meccanismo generico data-driven.
- Item editor per augments/socketables e catalysts.
- Verifica completa macOS + GeForce NOW per PoE 1 e PoE 2.
- Notarization è esplicitamente fuori scope.

## Indicazione per riprendere il lavoro

Se un'altra IA apre il repository in VS Code, il primo compito dovrebbe essere:

1. leggere `CONTEXT.md` e `docs/EE2-PARITY-PLAN.md`;
2. controllare `git status`, `git log` e lo stato del WIP;
3. eseguire `swift test` sul Mac prima di modificare ulteriormente il codice;
4. correggere solo i problemi dimostrati e aggiornare la PR #1 esistente.
