# TurnKey RustDesk

[English](README.rst)

Server RustDesk personale per la teleassistenza, basato su **TurnKey Core 19**
(Debian 13) e sugli strumenti TurnKey: Confconsole, Webmin, TKLBAM. Si installa
da ISO o container, oppure con uno script su un TurnKey Core già pronto.

È un'appliance di prova non ufficiale: TurnKey GNU/Linux e RustDesk sono
progetti separati.

- `hbbs` e `hbbr` 1.1.16 dai pacchetti ufficiali, con SHA-256 fissato, eseguiti
  da un utente senza privilegi
- ID server e relay utilizzabili solo con la chiave pubblica del server
- nginx: pagina di download e RustDesk via WebSocket sulla porta 443
- DNS dinamico tramite `turnkey-lexicon`, con le credenziali già salvate da
  Confconsole per il certificato
- menu **Confconsole > Advanced > Rustdesk** e comando `turnkey-rustdesk`

## Installazione da ISO o container

Al primo avvio vengono chiesti la password di `root` e il nome pubblico del
server. La chiave del server viene creata in quel momento: nell'immagine non ce
n'è nessuna. Per l'avvio non presidiato il nome si imposta con `APP_DOMAIN` in
`/etc/inithooks.conf`.

Poi mostra i dati per i client:

```bash
turnkey-rustdesk info
```

## Installazione su un TurnKey Core esistente

Serve un TurnKey Core 19 con accesso a Internet. Fai prima uno snapshot.

Copia questa cartella sul server e, da `root`:

```bash
bash install.sh assistenza.example.org
```

Lo script si può rilanciare: conserva impostazioni, pagina web e chiave. Alla
fine mostra i dati per i client e un controllo generale, che puoi ripetere:

```bash
turnkey-rustdesk check
```

`[warn]` su certificato, DNS e DNS dinamico è normale finché non completi la
configurazione qui sotto. Un `[FAIL]` sul DNS è normale finché il record non
esiste.

## Prova in LAN

Nei client RustDesk standard, in *Impostazioni > Rete*, inserisci:

- **ID server:** l'indirizzo IP locale del server
- **Key:** quella mostrata da `turnkey-rustdesk info`

Lascia vuoti gli altri campi. Per provare anche il relay, collegati all'ID
aggiungendo `/r` alla fine (per esempio `123456789/r`).

## Certificato e DNS (Cloudflare)

1. In Cloudflare crea un API token limitato alla tua zona, con permessi
   **Zone / Zone / Read** e **Zone / DNS / Edit**.
2. Nella console del server: **Confconsole > Advanced > Let's Encrypt**, chiedi
   il certificato con **DNS-01**, provider **cloudflare**, e attiva il rinnovo
   automatico. Non servono porte aperte.
3. Attiva il DNS dinamico. Crea il record A se manca, poi controlla l'IP
   pubblico ogni 5 minuti:

```bash
turnkey-rustdesk ddns on
```

Il record deve restare **DNS only** (nuvola grigia): il proxy di Cloudflare non
inoltra le porte di RustDesk. Se il nome ha un record AAAA, eliminalo, a meno
che il server non sia raggiungibile anche in IPv6.

Per scoprire l'IP pubblico il server interroga `one.one.one.one` e, come
riserva, `api.ipify.org`.

## Router

Assegna al server un IP locale fisso e inoltra queste porte:

| Porta | Protocollo | Uso |
|---|---|---|
| 21115-21117 | TCP | test NAT, ID, relay |
| 21116 | UDP | ID |
| 443 | TCP | download, WebSocket |

Non inoltrare 22 (SSH), 12321 (Webmin), 21118 e 21119. Il port forwarding si
prova solo da un'altra rete, per esempio con lo smartphone in 4G/5G.

Se dalla LAN il nome pubblico non funziona, il router non supporta il NAT
loopback: aggiungi al DNS locale il nome del server con il suo IP interno.

## Banda del relay

I client si collegano **direttamente** tra loro: il server li mette in contatto e
di norma lo schermo non passa da lui. Il relay serve solo quando il collegamento
diretto non riesce, per esempio con alcune reti mobili o firewall aziendali.

La "connessione solo tramite relay" di RustDesk fa il contrario: manda tutto
attraverso il server e consuma la sua linea. Qui è disattivata
(`ALWAYS_USE_RELAY=N`); lasciala disattivata anche nei client.

Il relay parte con limiti bassi, 4 Mbit/s in totale, 3 per sessione e 1 dopo un uso
prolungato, perché ogni sessione tra due client esterni occupa la linea sia in
ricezione sia in **invio**.

Limiti in Mbit/s: totale, per sessione, per sessione dopo un uso intenso e
prolungato. Tieni il totale sotto la velocità di **upload** della linea:

```bash
turnkey-rustdesk bandwidth 20 10 4    # con una linea veloce
```

## Chiave del server

I client sono legati alla chiave pubblica. Se la chiave si perde, vanno tutti
riconfigurati: salvane subito una copia **fuori dal server**.

```bash
turnkey-rustdesk backup-key /root/rustdesk-key.tgz
```

Per ripristinarla su una nuova installazione:

```bash
turnkey-rustdesk restore-key /root/rustdesk-key.tgz
```

Il file contiene la chiave privata: chi lo possiede può impersonare il server.

## Client da scaricare

I file copiati in `/var/www/rustdesk/download/` compaiono su
`https://NOME/download/`, visibili a chiunque.

## Struttura

I file seguono la struttura delle appliance TurnKey (`Makefile`, `plan/`,
`conf.d/`, `overlay/`): la stessa base serve per la ISO, creata con TKLDev, e per
`install.sh`. `tests/v19.sh` prova un server installato, protocollo RustDesk
compreso:

```bash
TKL_TEST_RESULT=/tmp/risultato bash tests/v19.sh
```

## Licenza

GPL-3.0. RustDesk Server è un progetto separato, con licenza AGPL-3.0.
