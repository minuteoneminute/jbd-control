# MPPT catalog and solar configuration

Reviewed 2026-12-23 against the [Ronic Energy controller category](https://www.ronicenergy.com/catalog/controlere-incarcare-solara-mppt-44) and the individual product pages linked by `MpptCatalogEntry.source` in `app/lib/mppt_catalog.dart`. The selectable catalog contains only the 12 Bluetooth-capable MPPT/DC-DC models (included or optional module). Accessories and the six non-Bluetooth controllers are excluded from new choices; legacy entries below remain solely to preserve saved configurations. The catalog is bundled for offline use and does not scrape the shop on a customer's phone.

| Model | Solar charge A | Max PV Voc V | Nominal battery V | PV W at 12 / 24 V | Bluetooth |
| --- | ---: | ---: | --- | --- | --- |
| WIN2075-K | 20 | 75 | 12 / 24 | 260 / 520 | Included |
| WIN40100-K | 40 | **95** | 12 / 24 | 520 / 1040 | Included |
| WIN60100-K | 60 | 100 | 12 / 24 | 800 / 1600 | Included |
| MS2420N | 20 | 100 | 12 / 24 | 300 / 600 | Included |
| MS2440N | 40 | 100 | 12 / 24 | 600 / 1200 | Included |
| MPPT1050-BT | 10 | 45 | 12 | 130 / — | Included |
| MPPT5025A-DUO-BT | 25 | 50 | 12 | 350 / — | Optional module |
| MPPT5030-DUO | 30 | 50 | 12 / 24 | 390 / 780 | Optional module |
| BS126030 | **30 solar** | 50 | 12 | 430 / — | Optional module |
| M2430ND | 30 | 60 | 12 / 24 | 450 / 900 | Included per detailed specs |
| B2B121230 | 30 DC-DC | — | 12 | — | Optional BT-10 |
| B2B1260 | 60 DC-DC | — | 12 | — | Optional BT-10 |
| BL-912 | 20 | 50 | 12 / 24 | 250 (single published maximum) | None |
| MPJ2024-20A | 20 | 100 | 12 / 24 | 260 / 520 | None |
| MPJ2024-40A | 40 | 100 | 12 / 24 | 520 / 1040 | None |
| RS48L40 | 40 | 150 | 12 / 24 / 36 / 48 / 51.2 | 560 / 1120 | None; optional Wi-Fi outside this integration |
| RS48L60 | 60 | 150 | 12 / 24 / 36 / 48 / 51.2 | 840 / 1680 | None; optional Wi-Fi outside this integration |
| RS48L80 | 80 | 150 | 12 / 24 / 36 / 48 / 51.2 | 1120 / 2240 | None; optional Wi-Fi outside this integration |

RS 36 V / 48 V solar ratings are also stored; no PV maximum is inferred for 51.2 V. BS126030's 60 A DC-DC rating is not used as its solar charge rating. The MS2420N and MPJ2024-40A descriptions have copied model headings; the product title, charging current and power values establish the selected variant. M2430ND's overview says optional monitoring while its detailed specification and Bluetooth attribute say included; the catalog follows the detailed specification. Product/module revisions must still be checked on the actual unit.

Product catalog membership does not establish Bluetooth protocol interoperability. New devices scan and connect first. Only after a validated live read does the app offer model selection, restricted to Bluetooth entries and compatible known profiles. Cancelling model selection retains the connected generic device; its model can be assigned or changed later. Nameplate metadata never overrides the identified transport family. Unsupported devices cannot acquire fabricated readings from nameplate parameters. Existing `manual` equipment remains readable after an update, but the normal add flow no longer creates offline configurations. Their sessions reject start/tick before any transport factory can run. They never enter a combined live battery/solar snapshot.

Solar arrays belong to one saved MPPT device. Their identity, Pmax, optional Vmp/Imp/Voc/Isc, panels per series string and equal parallel string count persist with the equipment. Series multiplies voltage, parallel multiplies current, and both multiply nameplate power. Missing electrical values remain unknown. Values are nameplate/STC values, not cold-temperature installation approval. The UI flags published Voc and power limits and explains cold Voc. No nameplate entry writes to a charger or BMS or supplies live production. The same panel target and equipment pages are used by the real combined diagram and isolated demo.

The demo is 12 V nominal LiFePO4 (4 cells), with matching pack protection parameters, identity, MPPT setpoints and 24-hour history. Its generic simulated 60 A controller and 2 × 400 W panels are demonstration equipment, not a claim that a catalog unit supports all of the simulated controls. Every demo change stays in its own in-memory stores.


DC-DC and hybrid equipment uses the same controller area, with a small type label rather than a separate navigation section. Catalog BS126030 stores 30 A solar and 60 A DC-DC separately; M2430ND stores 30 A for each. Custom profiles can declare MPPT, DC-DC or hybrid. A pure DC-DC profile does not invent PV voltage, power or panels. This metadata does not add transport support. ChargerConnect validated identity types 4/16 indicate hybrid, 5/17 DC-DC, and 6 AC. Unsupported types (excluding the now documented read-only DC-DC 5/17 channels) remain rejected by telemetry decoders; connection UI identifies unsupported types and explains when reading is unavailable. Neither a BLE name nor an optional BT10 module establishes the equipment type. Type 16 monitors the solar channel of a hybrid; it does not establish a total DC-DC + solar current. Only the channel actually read enters the balance.

The extra input branch estimates `battery net current - sum(selected, linked controller output currents)` on the battery side. It never subtracts PV input current or combines nominal model ratings. Every linked output must pass the existing freshness, wiring, port and voltage checks; this estimate additionally requires timestamps within 3 seconds. A residual must exceed max(1 A, 10% of the larger current), persist for at least 6 seconds and have at least 3 distinct aggregate timestamps. Duplicate renders do not count as new readings. Missing, stale, unsynchronised or noisy data, pauses and long gaps remove the branch. Its watts use the BMS voltage. The residual is an approximate minimum unmetered contribution (unmeasured loads may increase actual input), not proof of an AC-DC charger or measured consumption. A tooltip explains the distinction. Delivered energy is now labelled controller energy, since a monitored output may include a non-solar source. Demo scenario “Altă sursă” demonstrates this balance while preserving the original 12 V system and complete battery details.

The DC-DC category was fetched directly again on 2026-12-23 after the user clarified scope. B2B121230 (30 A, 12→12 V, 390 W output) and B2B1260 (60 A, 12→12 V, 780 W output) use optional BT-10/ChargerConnect. Their published output powers are not stored as PV limits. The SRNE DCI12-1230 item is explicitly excluded at the user's request; no SRNE catalog entry or driver is added.

Read-only ChargerConnect types 5 (B2B) and 17 (hybrid B2B channel) now use the same validated E2 transaction and common output fields documented by MainActivity, Constant.REQUEST_BASE_DATA_COMMAND and BaseDataBean.parseData. Output current is bytes 2–3 / 10 A; battery voltage 4–5 / 100 V; battery charge energy 25–27 Wh. BaseDataFragment.onAcceptBaseData uses bytes 34–35 / 10 V for starter battery voltage on these types. PV, LOAD and auxiliary-output fields are hidden for DC-DC; their unrelated payload values never become measured solar input. No switching, mode selection or charging writes are enabled for these types. Types 4 (unselected hybrid), 6 (AC) and unknown identities remain rejected. Validation uses a synthetic frame with deliberately populated irrelevant fields, corrupted-checksum rejection, session identification, model persistence and a battery/DC-only UI case; physical confirmation is still pending.

DC-DC history plots measured battery-side output power, with no fabricated PV series. Starter battery voltage is retained in JSON history and the additional CSV column `starter_battery_V`; unavailable PV columns remain blank. Mixed MPPT/DC systems sum only solar-capable sources for the PV figure, while all linked monitored outputs enter battery balance.
