# PDF Studio (Flutter)

Starter multipiattaforma Android/iOS per:
- importare e visualizzare PDF;
- navigare tra pagine e cercare testo;
- aggiungere testo al PDF;
- acquisire una firma disegnata e inserirla nel documento;
- applicare una firma crittografica CMS usando un certificato P12/PFX e la relativa password;
- salvare e condividere il risultato.

## Avvio

```bash
flutter create --platforms=android,ios .
# Mantieni la cartella lib e sostituisci pubspec.yaml con quello incluso.
flutter pub get
flutter run
```

## Nota importante sulla modifica del testo originale

Questa base **aggiunge nuovo testo** al PDF; non sostituisce in modo affidabile il testo già esistente. Il motore Syncfusion consente estrazione del testo, coordinate e dettagli dei font, oltre a modifiche e annotazioni, ma la sostituzione richiede una logica dedicata per ogni pagina: individuare il testo e i suoi bounds, coprire il contenuto precedente, gestire font/encoding e ridisegnare il testo. Per PDF scansionati serve OCR. Non è corretto presentare una semplice sovrapposizione come modifica del testo originale.

## Firma disegnata vs firma digitale certificata

La firma disegnata è una firma grafica. È disponibile anche una firma crittografica CMS con certificato `.p12/.pfx` e chiave privata. Questa implementazione è un punto di partenza tecnico: prima di uso produttivo vanno aggiunti verifica della catena di certificazione, revoca/OCSP, timestamp attendibile, profilo PAdES richiesto e test di interoperabilità. Non inserire certificati o password hardcoded nell'app.

## Licenza Syncfusion

I pacchetti `syncfusion_flutter_pdfviewer` e `syncfusion_flutter_pdf` richiedono una licenza commerciale oppure l'idoneità alla Community License. Verificare le condizioni prima della distribuzione.

## Prossimi moduli da implementare

1. Annotazioni evidenziatore/sottolineatura e disegno.
2. Selezione visiva della posizione di testo e firma sulla pagina.
3. Gestione pagine: ruota, elimina, riordina, unisci/dividi.
4. Sostituzione testo originale con gestione font e fallback OCR.
5. Firma PAdES/certificata, verifica e timestamp.
6. Test su PDF protetti, scansioni, font incorporati e documenti multipagina.
