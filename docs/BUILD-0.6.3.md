# 0.6.3: one flat grey LCD on the 15C and 16C

- art/tools/flat_lcd.py fills the LCD glass of face_{15c,16c}_nolcd.png with one flat #898989 (137; the 16C glass
  mean after grey_lcd.py was 136.6), no gradient, 1.5 px soft edge; glass 15C x360-1300 y97-287, 16C x347-1300 y90-291.
  Originals of 0.6.2: art/faces/face_{15c,16c}_nolcd_old4.png.
- LCDView: the drawn glass gradient is flat when the colour is ModelColors.greyLCD (0x898989); the 12C keeps its green gradient.
- Screens: lcd-15c-vs-16c-0.6.3.png, lcd-15c-photo-{before,after}-0.6.3.png. MARKETING_VERSION 0.6.3.
- On the Mac, old builds moved to build/old builds/ (running apps skipped).
