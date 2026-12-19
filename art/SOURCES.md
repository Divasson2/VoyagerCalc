# Photo sources

All three faces are cropped from product photos on Jose's shop, thecalculatorstore.com.
I downloaded them on 2026-10-10 and saved the files untouched in `originals/`. ePages only
serves these files at the sizes below: no larger variants exist under the same folder, and
the `/storage/images/...?width=` resizer gives back the same 1500 x 1000 picture more
heavily compressed. So these are the largest straight-on front photos the shop has.

| Model | File in originals/ | Image URL | Found on | Size (px) | SHA-256 |
|---|---|---|---|---|---|
| HP-12C | hp12c_P1040477.JPG | https://www.thecalculatorstore.com/WebRoot/StoreES3/Shops/eb9376/67D1/AB31/55E7/8EE5/2F8E/0A02/1021/4D15/P1040477.JPG | https://www.thecalculatorstore.com/p/12c-financial-calculator-enhanced-1 (the same photo is also at https://www.thecalculatorstore.com/WebRoot/StoreES3/Shops/eb9376/623C/921C/209B/35E5/AC4B/0A02/1021/A7EC/P1040477.JPG on /p/12c-financial-calculator) | 1397 x 1050 | c453f2f15c35de701cda312942fe8d54e6c36fb53eff5339168c69507511e7c2 |
| HP-15C CE | hp15c_HP15c-front-300dpi.jpg | https://www.thecalculatorstore.com/WebRoot/StoreES3/Shops/eb9376/67E2/E16F/B12D/0DFF/5C79/0A02/1021/CE73/HP15c-front-300dpi.jpg | https://www.thecalculatorstore.com/c/hp15c (category page; the product page /p/hp15c-collector-s-edition-enhanced has a slightly more compressed copy, HP15c-front-web.jpg, also 1050 x 1050) | 1050 x 1050 | 55739bf4d537dcde1b98c0b9ce4c01e5033b000d0cd0994a38f2eeb48c9499d9 |
| HP-16C CE | hp16c_HP16c-front-web.jpg | https://www.thecalculatorstore.com/WebRoot/StoreES3/Shops/eb9376/6915/9B0D/9149/F635/5701/52DF/D022/82E7/HP16c-front-web.jpg | https://www.thecalculatorstore.com/p/hp16c-collector-s-edition and https://www.thecalculatorstore.com/c/hp16c-ce (a byte-identical copy is on /p/hp-12c-15c-ce-and-16c-ce-voyager-pack) | 1500 x 1000 | ddb454695af85d7ae246d3556913da5b6f0079ebc64a24de8164eb8076e20783 |

How much of each photo is calculator, before any upscaling (from `tools/rectify.py`):
- 12C: 969 x 590 px. A real camera photo (P104xxxx is a Panasonic file name). It had a little keystone (the top edge was 964 px wide, the bottom 975 px), which is now corrected.
- 15C CE: 965 x 598 px, already square to the frame (rotation 0.02°).
- 16C CE: 815 x 502 px, already square to the frame (rotation 0.04°). This is the smallest of the three.

Other candidates I checked and did not use:
- The pack photos (IMG-2676..2679): 12C, 15C and 16C stacked in portrait. Too small, and shot at an angle.
- P1040496.JPG: a 12C **Platinum**, not the gold 12C.
- HP12c_Menu_on_screen.jpeg, IMG-1193/1194: the 12C in its blister pack.
- Side views (HP15c-left/right-web, HP16c-left-web), box shots and overlay shots.
- HP16c-picture---1.jpeg (1009 x 650): a 16C overlay on a 12C, not the CE.

Note for Jose: the 15C CE and 16C CE front pictures look like the press / packaging renders
that came with the products (the -300dpi / -web file names, seamless white background,
perfectly square). Please make sure the app can use them, as well as the 12C photo, before
any App Store submission. The HP logo on all three faces also has to be replaced or removed
before then (see README.md).

Update 2026-10-25: the 16C face now comes from `originals/hp16c_CE_front_hires_cmyk.jpg` (5906 x 3937, CMYK, 300 dpi; sent by Jose in chat;
SHA-256 ae40b6af25226cedb5d8167efeb038a3b627be4ddbd71fb4f14b7e8f62999f67), RGB copy `hp16c_CE_front_hires_rgb.png`. Calculator 3207 x 1976 px.
