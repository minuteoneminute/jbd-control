Protocol fixtures (raw measurement frames only):

- `solarlife_official_demo.hex`: built-in demo frame in SolarLifeBT 1.1.7, `d0/c.java`, `DetailBean.get`; APK extracted from the user's Google Play installation.
- `olys_official_demo.hex`: `Constant.testdata`, ChargerConnect 1.6 manufacturer APK from https://www.olyssolar.com/product_Info-31-53.html .
- `chargepro_hqst_capture.hex`: public physical HQST capture, run3 group1, https://github.com/ddrown/ble-solar/blob/main/tests/test_decode.py . Independently reported: 13.9 V, 17.59 A, 244 W PV, 68.5 V PV, 37 C, 321 Wh today, 1723 Wh total. This is not a capture of the user's hardware.

Demo frames verify format and units, not compatibility with every physical controller. No app implementation or vendor artwork is included in the product.

`solarlife_official_demo.hex` has an invalid standard Modbus CRC (`d1f1` versus calculated `b56a`) and is deliberately rejected. It is not evidence of working hardware. `solarlife_physical_capture.hex` is the published 82-byte-payload, physical 12 V controller response from https://github.com/subDesTagesMitExtraKaese/solarlife-mppt-ble-client/blob/main/tests/framing_test.py . The driver requests exactly 41 registers, 0x3030..0x3058, using a standard CRC.
