# MP-split fase 5b-2 — keuzes voor Dennis (stap 1) + input/FX-draad (stap 2)

Status: stap 1 = keuzes A/B, **besloten**. Stap 2 = input-routing + FX-puls + de gekozen HUD, **gebouwd** op `mp-split/5b-2` (basis `feature/mp-split` @ dac2ff49, na #614 T1 en #616).

**Besluiten**
- **D-2 = A2**: 2–3 snelknoppen naast Aanval, géén Ring voor MP-skills (Dennis 02-12 07:37 Europe/Amsterdam, zoals doorgegeven door RPG FORGE).
- **Snelknoppen tonen standaard de eerste 3 vrijgespeelde (ontgrendelde) skills** in klasse-volgorde (Dennis 02-12 08:37 Europe/Amsterdam, zoals doorgegeven door RPG FORGE). Was TEMPORARY ASSUMPTION, nu besloten. Een menu om die drie om te wisselen komt in een **aparte PR na #617**, niet in deze stap.
- **D-3 = B1**: de wapenmeter van de gast is hetzelfde 64 × 2-balkje in het heldframe als in solo, waarde uit de host-snapshot (Dennis 02-12 07:38 Europe/Amsterdam, zoals doorgegeven door RPG FORGE).
- **Ring-knop verborgen in MP**: de 3 snelknoppen vervangen hem; solo houdt de Ring (Dennis 02-12 09:13 Europe/Amsterdam, zoals doorgegeven door RPG FORGE).

**Schermnamen van de 25 klasse-skills zijn Engels** (besluit Dennis, 2 dec 2026 06:43 Europe/Amsterdam). Bron in code: `MpClassData.skill_name(id)` ← `data/mp/klasse_skills.json` (`naam`). Interne ids blijven Nederlands.

| Klasse | Skills (positie 1..5 = `cast_idx`) |
|---|---|
| warrior | Whirl Slash, Challenge, Shield Bash, Bulwark, Earthsplitter |
| mage | Spark, Arc Jab, Chain Lightning, Frost Snare, Fireball |
| priest | Minor Heal, Staff Smash, Major Heal, Group Heal, Pillar of Light |
| psytech | Arc, Prism Ring, Lightning Flash, Overload, Thunderstorm |
| archer | Piercing Shot, Volley, Pinning Arrow, Evasive Shot, Rain of Arrows |

Deze notitie is per vraag op zichzelf leesbaar, zodat Forge A en B één voor één kan voorleggen.

---

## Gemeten scherm en tikmaten (voor A en B)

Uit de code (gemeten op e24a1703; ongewijzigd op dac2ff49), niet geschat:

| Wat | Waarde | Bron |
|---|---|---|
| Viewport (basisresolutie) | **384 × 216** eenheden | `project.godot` (`window/size/viewport_*`); stretch `viewport`, aspect `expand`; `run/max_fps=60` |
| Desktop-venster | 1152 × 648 (3×, alleen override) | idem |
| 48 dp in speeleenheden | **25 eenheden** (`UiTouch.TOUCH_MIN := 25` ≈ 47,6 dp) | `scripts/ui/ui_touch.gd`: telefoon landschap ~411 dp hoog → 1 eenheid ≈ 1,9 dp, 48 dp ≈ 25,2. Het tikvlak mag groter zijn dan de art. |
| Joystick | midden-links, y = 60 % van de hoogte; straal **23 px** (30 × `JOY_SCALE` 0,75); art-ring 60 × 60; tikvlak 2,2× de straal | `touch_controls.gd`, `som_data.gd` |
| A (aanval) / B (dodge in de arena) | rechtsonder; straal **15** (zichtbaar 30 × 30), tikvlak 1,25× (diameter **37,5**). B staat linksonder van A (`-2,3 × straal, +0,8 × straal`) | `touch_controls.gd` |
| Knoppenrij rechtsboven (Action-arena) | **[RUN] [Swap] [Codex] [Ring] [MENU]**; veld: [RUN] [MENU]. Art 38 × 14, tikvlak **46 × 25** (`TOP_BUTTON_SIZE`, bewust op `TOUCH_MIN`) | `som_hud.gd`, `som_data.gd` |
| Opties-schaal | touch_size Small/Normal/Large = ×0,85 / ×1,0 / ×1,15 | `settings.gd` |
| D-pad | **weg**; Action-HUD geldt overal (Dennis, 21 okt 2026) | `touch_controls.gd` |

Nieuwe tikdoelen dus **minimaal 25 × 25 eenheden**, niet 48 viewport-pixels (dat zou een kwart van de schermhoogte zijn).

---

## Vraag A — Skill kiezen: Ring of snelknoppen? (D-2)

In solo kies je skills en spreuken via de **Ring-knop** rechtsboven: een radiaal pauzemenu (Secret of Mana-stijl, `get_tree().paused`, drie tabbladen Items / Skills / Magie, ellips-straal 76 × 45, daarna 0,35 s `RING_CAST_DELAY`). Op de telefoon is dat nu de **enige** weg naar skills; A is aanval, B is dodge.

In MP staat `mp_cast` op de host; sinds stap 2 kan elke stoel een skill sturen (`BTN_CAST` + `cast_idx`), alleen de knop/Ring-invulling ontbreekt nog. Per klasse ontgrendel je 1 skill op lv 1 tot **5** op lv 25. De bestaande Action-HUD (joystick + rij Swap/Ring/Run/Menu) blijft; Dennis wil die HUD overal, geen D-pad.

In co-op pauzeert de Ring de wereld **nu al niet** (`coop_ring_no_pause = true` in `setup_coop`). Een echte pauze zou de host-sim voor iedereen stilzetten. Schermnamen: Engels, via `MpClassData.skill_name`.

### A1 — Radiale Ring op de bestaande Ring-knop

**Layout.** Geen nieuwe knoppen. Tik op Ring (rechtsboven, tikvlak 46 × 25) opent hetzelfde soort ellips-menu in het midden van 384 × 216, ruim uit de buurt van joystick (links) en A/B (rechtsonder). Tot 5 skill-iconen op de ellips; Engelse naam (`MpClassData.skill_name`) onder het icoon (kort, 8 px-font zoals nu). Items-tab: **TEMPORARY ASSUMPTION** — blijft staan zoals solo, tenzij later anders besloten.

**Aanraken / invoer.** Gast en host kiezen lokaal een skill-id; de gast stuurt die naar de host (`BTN_CAST` + `cast_idx` 1..5 in byte 5 van de bestaande 6-byte input). De host roept `mp_cast` aan en is autoritatief: ongeldig (CD, geen MP, meter niet vol, KO) = stil negeren. De wereld in MP blijft lopen (huidige gedrag, geen desync door lokale pauze). **TEMPORARY ASSUMPTION:** geen slow-motion alleen op één toestel (dat zou het beeld van host en gast uit elkaar trekken).

**Cooldown.** Iconen gedimd als ze niet mogen: alle spreuken samen (gedeelde `spell_cd` 60 ticks, TEMPORARY ASSUMPTION uit 5b-1), technieken gedimd zolang `meter_ticks` < 60. Optioneel een dunne taartpunt op het icoon. De HUD leest de snapshot, niet een lokale schatting.

**Voor.** Past in de HUD die je overal wilt; schaalt naar 5 skills; zelfde spiergeheugen als solo; geen extra duimdrukte rechtsonder. **Tegen.** Onder vuur kieer je trager dan met een vaste knop; in MP geen pauze om rustig te kijken. **60 fps.** De Ring bestaat al in solo (CanvasLayer, ~5 knoppen): verwaarloosbaar.

### A2 — 2–3 snelknoppen naast Aanval

**Layout.** Twee of drie knoppen (25 × 25, `TOUCH_MIN`) links van B, in een kleine boog boven/links van A, zonder de joystick te raken. Icoon + korte Engelse naam (`MpClassData.skill_name`) (of alleen icoon + tooltip). De Ring-knop kan blijven voor items, of leeg.

**Aanraken / invoer.** Tik = dezelfde host-draad: skill-id omhoog, host `mp_cast`. **Besloten** (Dennis 02-12 08:37, zoals doorgegeven door RPG FORGE): de knoppen tonen de eerste 3 vrijgespeelde skills van de klasse (op lv 25 heb je er 5, dus 2 staan niet op een knop). Een wisselmenu om die drie te kiezen is een vervolgstap, in een aparte PR na #617.

**Cooldown.** Per knop dimmen + taartpunt, zelfde snapshot-regels als A1.

**Voor.** Sneller voor je vaste twee (bijv. Shield Bash of Fireball). **Tegen.** Past krap: A/B zitten al in de hoek, in sommige kamers staat ook de KERN-pil (46 × 17) boven A; 5 skills passen niet; extra HUD naast de Action-HUD die je overal gelijk wilt. **60 fps.** 2–3 Control-knoppen, verwaarloosbaar; wel meer mis-tiks in een volle hoek.

### A3 — Hybride: Ring + 1 of 2 vastgezette snelknoppen

**Layout.** De Ring (A1) blijft de volledige lijst. Daarnaast één (max. twee) snelknop van 25 × 25 links van B, vastgezet vanuit de Ring (lang indrukken = pin). **TEMPORARY ASSUMPTION:** pins gelden per klasse, alleen deze run (nog geen extra save-veld).

**Aanraken / invoer / cooldown.** Identiek aan A1+A2 (zelfde skill-id naar de host, snapshot-CD).

**Voor.** 5 skills blijven bereikbaar, je favoriet is één tik. **Tegen.** Toch een extra widget in de A/B-hoek; iets meer uitleg voor de speler. **60 fps.** Verwaarloosbaar.

### Advies A (stap 1) — besloten: **A2** (Dennis 07:37)

Oorspronkelijk advies was **A1** — gebruik de Ring-knop die er al is, geen nieuwe drukte op 384 × 216, en alle 5 skills blijven bereikbaar; in MP de wereld niet pauzeren (dat doet co-op nu al zo).

---

## Vraag B — Wapenmeter voor de gast? (D-3)

Een techniek (bv. Shield Bash, Volley, Staff Smash) mag alleen bij een **volle wapenmeter**: in MP is dat `meter_ticks` 0..60 per stoel, 1 tick per frame, niet tijdens een slag, leeg na een techniek (5b-1, TEMPORARY ASSUMPTION). Spreuken gebruiken de meter niet, wel MP + de gedeelde spreuk-CD.

In solo zie je de meter als een **balk van 64 × 2 px** onder je eigen held in het partijvak linksboven (frame 72 × 20, cyaan als vol, anders goud). In co-op tekenen die vakken nu **alleen naam + HP** — geen meter, geen stamina (`coop_hud_rows` levert die velden niet). De host heeft `meter_ticks` al in `_mp_state`; de gast ziet hem nog niet in de snapshot. Gewone slagen van gasten gebruiken nog een vaste multiplier, niet deze meter (5b-1: “gewone slagen van gasten zijn niet veranderd”).

De Action-HUD (joystick, A/B, rij rechtsboven) blijft; dit gaat alleen over wáár de gast zíjn eigen lading ziet.

### B1 — Zelfde meter als solo, onder de eigen held

**Layout.** In het partijvak linksboven (start 4,4; 72 × 20 per stoel, 21 px stap) dezelfde 64 × 2-balk als solo, op de bestuurde stoel — en goedkoop ook op de andere stoelen, zodat je ziet wanneer de tank een techniek klaar heeft. Het frame is nu al vol (in solo zitten lading en stamina tegen de onderrand); **TEMPORARY ASSUMPTION:** we passen de solo-plaatsing (y+15 lading, y+18 stamina) toe, eventueel het vak 2–4 px hoger, dat past nog ruim onder de knoppenrij rechtsboven.

**Aanraken.** Geen nieuwe knop, alleen een balk. De gast stuurt geen metercijfers; de host telt, de snapshot toont. **TEMPORARY ASSUMPTION:** `meter_ticks` (en `spell_cd` voor vraag A) komen in de bestaande stoel-snapshot, zonder de snapshot groter te maken dan nodig.

**Cooldown.** De balk ís de techniek-poort (leeg → vol in 1,0 s). Spreuk-CD hoort bij de skill-UI (vraag A), niet op deze balk.

**Voor.** Zelfde beeld als solo; iedereen in de partij is afleesbaar; nagenoeg geen extra tikconflicten. **Tegen.** Linksboven, dus niet onder je duim bij A; je kijkt even weg van de aanvalsknop. **60 fps.** Twee `draw_rect`-lijntjes per stoel, verwaarloosbaar.

### B2 — Compacte boog om de Aanval-knop

**Layout.** Een boog (streek 2 px, straal ~20–24) rond A rechtsonder, vult in 60 ticks, cyaan als vol. Alleen de **lokale** stoel (host of gast ziet zichzelf). De A-tikmaat blijft 30 / 37,5; de boog is puur tekenwerk.

**Aanraken / invoer.** Geen extra knop. Zelfde host-meter + snapshot als B1 (anders kan de gast de boog niet waarheidsgetrouw tekenen).

**Cooldown.** Alleen de techniek-meter; spreuk-CD niet hier.

**Voor.** Lading zit onder je duim, goed om een techniek te timen. **Tegen.** Andere stoelen onzichtbaar; nieuw widget naast A/B; wijkt af van solo. **60 fps.** Eén `draw_arc` per frame, verwaarloosbaar.

### B3 — Geen meter bij de gast (wel bij de host, of nergens)

**Layout.** Gast ziet niets; hooguit een toast bij “niet klaar”. Host kan optioneel B1 houden.

**Aanraken.** Geen. De poort blijft op de host bestaan: een te vroege techniek faalt stil.

**Voor.** Geen extra tekenwerk, geen snapshot-veld. **Tegen.** Een techniek *vereist* een volle meter; zonder balk is het gokken. Slechter dan solo. **60 fps.** Nul, maar dat weegt niet op tegen de bediening.

### Advies B (stap 1) — besloten: **B1** (Dennis 07:38)

**B1** — dezelfde balk als solo onder je eigen vak (en liefst ook de andere stoelen); verberg de meter niet voor gasten (B3), en bewaar een boog om A (B2) eventueel als latere polish bovenop B1, niet in plaats daarvan.

---

## Stap 2 — wat er níet van A/B afhangt

Ongeacht welke Ring/meter Dennis kiest, doet stap 2 dit (plan uit stap 1; wat er gebouwd is staat hieronder):

1. **Input-draad:** `BTN_CAST := 32` + `cast_idx` (1..5) in byte 5; pakket blijft **6 bytes** (`Protocol.INPUT_BYTES`). Oude clients sturen 0. Host is autoritatief via `mp_cast`; ongeldig = stil. Gast rekent geen schade of CD zelf.
2. **FX-puls naar gasten:** de bestaande `frame`-nibble (nu 0) draagt 1..5 = skillpositie; host houdt **6 ticks** vast, gast speelt de sheet op een stijgende flank (metadata staat al in 5b-1; afspelen is 5b-2).
3. ~~**Ring-bron**~~: vervalt met A2 (geen Ring voor MP-skills); de snelknoppen lezen `MpClassData` direct.
4. **T12:** pack/unpack-rondrit, foute index / KO / niet ontgrendeld genegeerd, FX-puls 6 ticks, input- en snapshot-grootte ongewijzigd.
5. **HUD-chrome** (Ring-invulling, snelknoppen, meterbalk) volgt pas ná je keuze op A en B; de draad en de FX kunnen eerder.

#614 (host tikt de wereld 1× per frame) is gemerged (e4172ef0), dus CD en meter lopen in echte frames.

---

## Stap 2 — gebouwd (alleen het MP-pad, additief)

- **Draad** (`net_codec.gd`): `BTN_CAST := 32`; `pack_input`/`pack_wire_input` krijgen een optionele `cast_idx` (byte 5, alleen met het bit, anders 0; clamp op `CAST_IDX_MAX`). `unpack_input` geeft alleen met het bit een `cast_idx`-sleutel: waarde buiten 1..`CAST_IDX_MAX` wordt 0/genegeerd. Zonder cast zijn bytes en dictionary identiek aan vroeger. Pakket blijft 6 bytes. `set_local_cast` gebruikt dezelfde grens.
- **Sessie** (`action_coop_session.gd`): leest `cast_idx` uit `coop_poll_local_input`, zet hem in de lokale host-rij en in het guest-pakket. `set_local_cast(idx)` voor tests/latere HUD.
- **Host** (`som_arena.gd`): `_apply_coop_input` → `mp_cast_from_input(slot, cast_idx, lock)` → `mp_skill_id_at` (positie in `MpClassData.skills(klasse)`) → `mp_cast`. Validatie blijft volledig in `mp_cast` (ontgrendeld, KO, CD, MP, meter, doel). Foute positie = niets (`mp_cast_rejected_idx` telt mee).
- **Aanvraag** (`mp_request_cast(idx)`): HUD-onafhankelijke ingang voor de Ring/knop. Host: bit 1 poll-frame. Guest: **3 frames** vast (`CAST_HOLD_FRAMES`), zodat het 30 Hz-inputpakket hem zeker meeneemt. **Host rising-edge** (per stoel, `_mp_cast_seen`): `mp_cast` alleen bij flank 0→1 of bij een andere `cast_idx` in dezelfde hold. Vastgehouden bits, herhaalde 60 Hz-ticks en dubbele pakketten geven precies één poging; loslaten (bit uit) en opnieuw indrukken is een nieuwe cast. Ongeldige `cast_idx` (0 of > `CAST_IDX_MAX`) telt niet als flank. Solo/Classic: weigert, `coop_poll_local_input` ongewijzigd.
- **FX-puls**: na een geslaagde `mp_cast` zet de host `frame` = positie (1..5) in de snapshot-spelersrij, **6 host-ticks** (`FX_PULSE_TICKS`, > 3-tick snapshotinterval bij 20 Hz). Guest speelt op de flank (0→n of n→m) `assets/fx/skills/<id>.png` als oneshot (frames/breedte/spiegelen uit `MpSkillRules`, 70 ms per frame); host speelt direct bij de cast. Signaal `mp_skill_fx(slot, id)` + begrensde `mp_fx_log`. Sheets worden bij `setup_coop` voorgeladen (`_mp_fx_preload` / `SomFx.tex`), niet bij de eerste cast. **De `frame`-nibble is de FX-puls, geen animatieframe van de held.** Als later echte animatieframes over de draad moeten, deze nibble niet hergebruiken: voeg een apart veld/byte toe en bump de snapshot-protocolversie (`codec_version`). Vastgelegd in `net_codec.gd` bij `_pack_player`.
- **T1-vervolg (eerste frame)**: `attach_arena` op een host-sessie met `arena_drive` zet `coop_host_driven` meteen. Daarmee kan het eerste frame na `setup_coop` niet meer 1× dubbel tikken (vroeger pas na de eerste `coop_host_step`). Guest en niet-gedreven sessies blijven ongemoeid.
- **A2 snelknoppen** (`scripts/mp/mp_quick_skills.gd`, alleen MP; `SomArena.mp_ensure_quick_skills` na `setup_coop`, kind van de SomHud-root). 3 knoppen van **25 × 25** (= `UiTouch.TOUCH_MIN`, zichtbaar = tikvlak) in een boog links/boven van B: Q1 links van B, Q2 boven-links van B (en links van het KERN-tikvlak), Q3 links van Q2. Plaatsing volgt `touch_controls.gd` (`b_center`, `button_radius`, `kern_rect`, `safe_inset`), dus mee met touch_size en safe-insets. Getest zonder overlap met A/B (tikcirkel straal × 1,25 = 18,75), joystick (tikcirkel), KERN/MENU/RUN, elkaar en de safe area, bij 0,85/1,0/1,15 en drie inset-sets. Tik = `mp_request_cast(cast_idx)` → BTN_CAST + cast_idx; de knop zit in groep `touch_priority`, zodat de joystick/A de tik niet ook pakt. `refresh()` loopt niet elke `_process`: alleen bij signaal `mp_quick_dirty` (snapshot op de gast, CD/meter-flank op de host, of na een geslaagde cast) en bij `refit()` (safe-insets). Dimmen leest `mp_skill_ready` in `_draw`. Label = eerste woord van `MpClassData.skill_name(id)` (max 5 tekens), geplaatst onder of naast de knop (niet meer op y+22 over het icoon). Icoon-slot = 16×16 op (4, 4) in het 25×25-frame. **Skill-iconen en knopframe van RPG ART** (BESLUIT Dennis 02-12 10:02 ja, zoals doorgegeven door RPG FORGE): `assets/ui/icons/mp_skills/<klasse>.png` (80×16, icoon n op x=(n-1)*16) en `assets/ui/knop_mp_snel.png` (50×25, frame 0 normaal / frame 1 ingedrukt); Nearest + AtlasTexture. Magenta PH blijft fallback als een texture ontbreekt. Dimmen: spreuk bij `spell_cd` > 0, techniek bij meter < vol (waarden uit de snapshot op de gast). **Besloten** (Dennis 02-12 08:37, zoals doorgegeven door RPG FORGE): standaard de eerste 3 vrijgespeelde skills in klasse-volgorde; de speler wisselt ze in het Quick Skills-menu (zie open punt hieronder). `entries()` leest de gekozen slots.
- **B1 meter**: `SomHud._draw_meter` is de bestaande solo-lijn (64 × 2 op y+15 in het 72 × 20-frame, cyaan als vol, anders goud), nu gedeeld door solo (lading) en de MP-stoelrijen (`coop_hud_rows()["meter"]` = `meter_ticks / 60`). Solo tekent exact dezelfde aanroep (mpsolobaseline ongewijzigd). De host stuurt per stoel `meter_ticks` + `spell_cd` in een **optionele snapshot-staart** na de roots (`[n] + n × 3 bytes`); zonder MP-stoelen geen extra byte. De gast simuleert niet, hij neemt de waarde over.
- **Tests**: `scripts/tests/mp_cast_tests.gd` (`--mpcasttest`, runner-only, geen tests.yml-rij, 65 checks): codec, host-pad (incl. remote wire-pakket), CD-weigering, foute positie, niet ontgrendeld, FX-puls aan/uit, guest-flank, aanvraag-vasthouden, eerste-frame-vlag, snapshot-staart, A2-maten/overlap/insets/tik→cast_idx/labels/dimmen, B1-maat/positie/snapshot-waarde/geen overlap, solo zonder snelknoppen en zonder MP-meter, 2 screenshots.
- **Screenshots** (testmock-kamer, 384 × 216; 3×-versies voor de telefoon): `mp_hud_a2_b1.png` (normaal; Arc Jab gedimd, meter 30/60) en `mp_hud_a2_b1_insets_groot.png` (safe-insets 24/6/32/16 + touch_size groot; spreuken gedimd door de gedeelde CD).

### Art (RPG ART) — ingebouwd (Dennis 02-12 10:02 ja)

- **Skill-iconen**: `assets/ui/icons/mp_skills/<klasse>.png` (80 × 16, 5 iconen in `klasse_skills.json`-volgorde). Icoon voor `cast_idx` n (vanaf 1) op x=(n-1)*16; 16 × 16 op (4, 4) in het kader. Code dimt; geen aparte dim-variant.
- **Knopframe**: `assets/ui/knop_mp_snel.png` (50 × 25; frame 0 normaal x 0..24, frame 1 ingedrukt x 25..49). Magenta PH alleen als fallback bij een ontbrekende texture.

TEMPORARY ASSUMPTION (tot de HUD-keuze / fase 10): `cast_idx` = positie in de klasse-lijst; 3 frames vasthouden; 6 ticks puls; 70 ms/FX-frame.

### Open punten

- Skill-iconen en knopframe: ingebouwd op branch `mp-split/skill-icons` (#620, Dennis 02-12 10:02 ja). PH blijft alleen fallback bij een ontbrekende texture.
- **Wisselmenu snelknoppen** (BESLUIT Dennis 02-12 08:37, zoals doorgegeven door RPG FORGE): standaard de eerste 3 vrijgespeelde; de speler wisselt ze in een menu. Gebouwd op branch `mp-split/quick-swap`. Paneel **Quick Skills** op het titel-personagescherm (naast Del), niet in het gevecht (eenvoudiger/veiliger; host blijft `mp_cast` valideren). Opslag: `user://mp/quick_slots.json` via MpStore (#605-pad), niet in characters.json. Een corrupt bestand wordt eerst naar `user://mp/quick_slots.corrupt.json` gekopieerd (een bestaande backup wordt niet overschreven; een geldig v1-bestand gaat nooit in quarantaine), daarna volgt een vers v1-bestand waarin elke nog-parsebare geldige uid-entry bewaard blijft (bij kapotte JSON is er geen parse-boom en valt er niets te redden), zodat opslaan niet permanent faalt en andere personages niet verloren gaan. `erase_for` op een corrupt bestand doet hetzelfde herstel (quarantaine + vers v1; bestaande backup niet overschrijven; geldig v1 nooit in quarantaine) in plaats van een no-op. Alleen vrijgespeelde, geen dubbele; ongeldige, verouderde of te-lege data (bv. `[1,0,0]` terwijl er 3+ skills vrij zijn) → default. Heeft een personage minder dan 3 vrijgespeelde skills, dan is het aantal HUD-knoppen gelijk aan het aantal vrijgespeelde (lege slots alleen achteraan in de default). Het paneel kan geen slot leegmaken. `mp_quick_skills.entries()` leest de gekozen slots. Iconen in het paneel: dezelfde ART-sheets als de snelknoppen; PH alleen als fallback.
- **Ring-knop in MP verborgen** (BESLUIT Dennis 02-12 09:13 Europe/Amsterdam, zoals doorgegeven door RPG FORGE): de 3 snelknoppen vervangen hem; geen lege tap-zone. Solo houdt de Ring. Gebouwd op branch `mp-split/ring-hide`.
- `scripts/tests/mp_host_tick_tests.gd`, header noemt `--mphosttick`; de echte vlag is `--mphosttest`. Niet aangepast (bestaande test, wacht op Dennis' ja). `T1_HOST_TICK.md` is bijgewerkt naar 44 checks.
