Protocol fixtures (raw protocol frames only):

- `solarlife_official_demo.hex`: built-in demo frame in SolarLifeBT 1.1.7, `d0/c.java`, `DetailBean.get`; APK extracted from the user's Google Play installation.
- `olys_official_demo.hex`: `Constant.testdata`, ChargerConnect 1.6 manufacturer APK from https://www.olyssolar.com/product_Info-31-53.html .
- `chargepro_hqst_capture.hex`: public physical HQST capture, run3 group1, https://github.com/ddrown/ble-solar/blob/main/tests/test_decode.py . Independently reported: 13.9 V, 17.59 A, 244 W PV, 68.5 V PV, 37 C, 321 Wh today, 1723 Wh total. This is not a capture of the user's hardware.

Demo frames verify format and units, not compatibility with every physical controller. No app implementation or vendor artwork is included in the product.

`solarlife_official_demo.hex` has an invalid standard Modbus CRC (`d1f1` versus calculated `b56a`) and is deliberately rejected. It is not evidence of working hardware. `solarlife_physical_capture.hex` is the published 82-byte-payload, physical 12 V controller response from https://github.com/subDesTagesMitExtraKaese/solarlife-mppt-ble-client/blob/main/tests/framing_test.py . The driver requests exactly 41 registers, 0x3030..0x3058, using a standard CRC.

- `chargepro_hqst_settings.hex`: public physical HQST capture, run3 group2, https://github.com/ddrown/ble-solar/blob/main/tests/test_decode.py . Independently reported: nominal 12 V, three 14.0 V boost/equalize values, two 12.6 V recovery values and 11.1 V over-discharge value. The individual boost/equalize roles are not independently established for every firmware.
- `solarlife_synthetic_settings.hex`: **synthetic**, not a hardware capture. Constructed from the read register map in Lumiax Modbus Communication Protocol V4.3, section 8, 0x9021..0x9029, with nine words `[3,1110,1260,1440,1480,1360,2,0,0]`. It verifies offsets and 12 V reference values on an AGM/24 V configuration; it does not prove physical SolarLife configuration compatibility. Source: https://www.lumiax.cn/kindeditor/attached/file/User%20Manuals/Accessories/Lumiax%20Modbus%20Communication%20Protocol%20%20V4.3.pdf .
