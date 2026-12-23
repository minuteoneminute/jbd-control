# MPPT catalog and solar configuration

Reviewed 2026-12-23 against the [Ronic Energy controller category](https://www.ronicenergy.com/catalog/controlere-incarcare-solara-mppt-44) and the individual product pages linked by `MpptCatalogEntry.source` in `app/lib/mppt_catalog.dart`. Accessories (displays, temperature sensors, Bluetooth modules) are excluded. The catalog is bundled for offline use and does not scrape the shop on a customer's phone.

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
| BL-912 | 20 | 50 | 12 / 24 | 250 (single published maximum) | None |
| MPJ2024-20A | 20 | 100 | 12 / 24 | 260 / 520 | None |
| MPJ2024-40A | 40 | 100 | 12 / 24 | 520 / 1040 | None |
| RS48L40 | 40 | 150 | 12 / 24 / 36 / 48 / 51.2 | 560 / 1120 | None; optional Wi-Fi outside this integration |
| RS48L60 | 60 | 150 | 12 / 24 / 36 / 48 / 51.2 | 840 / 1680 | None; optional Wi-Fi outside this integration |
| RS48L80 | 80 | 150 | 12 / 24 / 36 / 48 / 51.2 | 1120 / 2240 | None; optional Wi-Fi outside this integration |

RS 36 V / 48 V solar ratings are also stored; no PV maximum is inferred for 51.2 V. BS126030's 60 A DC-DC rating is not used as its solar charge rating. The MS2420N and MPJ2024-40A descriptions have copied model headings; the product title, charging current and power values establish the selected variant. M2430ND's overview says optional monitoring while its detailed specification and Bluetooth attribute say included; the catalog follows the detailed specification. Product/module revisions must still be checked on the actual unit.

Product catalog membership does not establish Bluetooth protocol interoperability. New live devices use the existing read-only identification and telemetry validation, including when a catalog model was selected. Unsupported devices cannot acquire fabricated readings from nameplate parameters. Models without Bluetooth, or the user's explicit offline selection, are saved as `manual` equipment. Their sessions reject start/tick before any transport factory can run. They never enter a combined live battery/solar snapshot.

Solar arrays belong to one saved MPPT device. Their identity, Pmax, optional Vmp/Imp/Voc/Isc, panels per series string and equal parallel string count persist with the equipment. Series multiplies voltage, parallel multiplies current, and both multiply nameplate power. Missing electrical values remain unknown. Values are nameplate/STC values, not cold-temperature installation approval. The UI flags published Voc and power limits and explains cold Voc. No nameplate entry writes to a charger or BMS or supplies live production. The same panel target and equipment pages are used by the real combined diagram and isolated demo.

The demo is 12 V nominal LiFePO4 (4 cells), with matching pack protection parameters, identity, MPPT setpoints and 24-hour history. Its generic simulated 60 A controller and 2 × 400 W panels are demonstration equipment, not a claim that a catalog unit supports all of the simulated controls. Every demo change stays in its own in-memory stores.
