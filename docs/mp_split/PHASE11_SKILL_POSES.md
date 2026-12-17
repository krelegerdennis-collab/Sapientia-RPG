# MP-split P11: skill-poses (bash, aimed, evade, cast_forward)

Bron: RPG ART RAAD-20 (`/workspace/art_mp/p11_skill_poses/`, SPEC.md §3). Geïntegreerd door RPG CODE op `feature/mp-split` @ 79c41a08 (Forge wees het paper_doll-werk toe).

## Wat
- 108 PNG's byte-identiek uit `uitvoer/` (sha256 per bestand gecontroleerd) onder `assets/sprites/paperdoll/{bash_swing,aimed_bow,evade_bow,cast_forward_caster}/` (27+26+26+28 lagen) + `schild_warrior/schild_bash_swing.png`. Alle 288x192 = 6 frames x 4 richtingen (down, left, right, up), release op frame 3. Geen art aangepast.
- `tools/handwerk.txt`: 110 regels toegevoegd (2 commentaar + 108 paden), bestaande regels onaangeraakt.
- `data/online/paper_doll_layers.json`: voorstel van RPG ART (alleen toevoegingen: 4 sheets en optiepaden; zonder `overlays.schild.sheets.bash_swing`, zie SPEC-conflict).
- `paper_doll_baker.gd`: 4 ids in `SHEETS` en `MP_SHEET_LIST`; `SHEET_LIST` (hub) ongewijzigd.
- `mp_paperdoll_look.gd`: `ANIM_SHEET`, `FRAMES` (ms uit SPEC), `LAZY_ANIM_CLASSES`, `is_lazy_anim`, klasse-check in `sheet_for`.
- `mp_paperdoll_seat.gd`: lazy-bake bij eerste `tex(anim)`.

| anim | sheet | klassen | ms (f0..f5) |
|---|---|---|---|
| bash | bash_swing | warrior, priest | 120/180/50/110/90/160 |
| aimed | aimed_bow | archer | 120/160/240/100/120/160 |
| evade | evade_bow | archer | 100/140/80/110/90/160 |
| cast_forward | cast_forward_caster | mage, priest, psytech | 160/180/200/120/160/200 |

## Lazy-bake
- De 4 anims staan NIET in `REQUIRED_ANIMS`: `required_sheets()`/`lazy_sheets()` (15 per klasse sinds #663 cast_swing/cast_bow) en `mp_paperdoll_9a_tests` (incl. regel 229) blijven gelijk. Niets bakt ze bij de start, de hub of `bake_all`.
- `MpPaperdollSeat.tex(anim)`: is de sheet nog niet gebakken en is de anim lazy, dan start de eerste aanroep één async-bake (`Baker.bake_sheets_async`, 1 sheet, 1 taak per sheet per stoel) en geeft `null` terug. De aanroeper (arena, `_pd_pose`) valt dan al terug zoals bij elke niet-klare sheet. Latere aanroepen (bij gebeurtenissen, niet per frame) ronden de klare taak af en leveren de textuur; `finish()`/`release()` wachten of weesen de taak.
- Geen taak bij: `hold_async` (tests), stoel zonder look, klasse zonder art (bash voor Archer, aimed/evade voor niet-Archer, cast_forward voor Warrior/Archer (die gebruiken `cast` = cast_swing/cast_bow uit #663)). Geen terugval-anim voor de lazy anims: `resolve()` geeft `sheet ""`. Merge met #663: FALLBACK_ANIM blijft leeg, goldens herberekend op 4881c580. Retry: een mislukte taakstart (-1) wordt niet als klaar gemarkeerd.

## SPEC-conflict (besluit gevraagd)
SPEC §3.3 wil `overlays.schild.sheets.bash_swing`. De bestaande `mp_paperdoll_9a_tests.gd:146` eist exact 2 overlay-sheets (`guard_swing`, `guard_hit_swing`) en mag niet gewijzigd worden. De overlay-regel is daarom NIET toegevoegd: de Warrior-bash toont voorlopig geen schild-overlay (`schild_bash_swing.png` staat wel in de repo en in handwerk.txt). Oplossing na akkoord: die ene regel in het json + regel 146 in de 9a-test naar 3 sheets.

## Niet gedaan (bewust)
- `data/mp/skill_anims.json` niet aangepast: de skill -> anim-toewijzing (SPEC §2) is voor COMBAT. Tot dan gebruikt geen skill de nieuwe anims; de infrastructuur is klaar en getest.
- Geen wijzigingen in `som_arena.gd`, `net_codec.gd`, `battle.gd`, tests.yml/workflows, `VERSION_ONLINE` (blijft 2) of de wire. Solo/Classic/LAN raken de seat nooit.

## Solo byte-identiek
`scripts/tests/mp_p11_poses_tests.gd` (runner-only, `--mpp11posestest`) bewaart sha256-goldens (gedumpt op base 4881c580, na de merge van #663 met feature/mp-split): per klasse x vereiste sheet (hub + lazy, 5 looks) de gebakken pixels, plus een digest over `Look.resolve/sheet_for/required/hub/lazy_sheets/FRAMES/cell_rect` voor de oude anims. Solo is identiek aan die base (4881c580); #663 zelf wijzigde de cast-sheets van Warrior/Archer al.

## TEMPORARY ASSUMPTION
- `ANIM_SHEET` gebruikt vaste sheetnamen (`aimed_bow`, `evade_bow`, `bash_swing`, `cast_forward_caster`) i.p.v. `aimed_{fam}`/`bash_{fam}` uit SPEC: de bestaande 9a-test vervangt `{fam}` door `swing` voor elke anim in `FRAMES`; `aimed_swing` bestaat niet en zou die (onveranderde) test breken. Klasse-beperking zit in `LAZY_ANIM_CLASSES`.
- Eerste gebruik geeft `null` (de pose speelt de eerste keer niet; een volgende keer wel). Geen voorbak bij de lobby; COMBAT/Forge kan later `bake_sheets_async` in de hub aanroepen als de eerste cast zichtbaar mist.
- Geen FALLBACK_ANIM voor de nieuwe anims (niet in SPEC).
- `skill_anims.json` blijft op COMBAT (zie boven).
- evade f1 (rij 42/43) is een bedoelde sprong (RPG ART).
