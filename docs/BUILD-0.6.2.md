# 0.6.2: neutral grey LCD on the 15C and 16C

- Reference: Jose's photo of an old 15C. LCD background sampled (median) #868D78 (luma 137); digits ~#040804 (near black).
  Neutralised to the same lightness: #898989.
- Photo faces: art/tools/grey_lcd.py desaturates the glass (pixels with G-B > 6 and luma > 60 in the LCD rect, soft mask)
  and scales its mean to grey 137, keeping the glass's own shading. Applied to face_{15c,16c}_nolcd.png
  (art/faces and app/Resources/Faces). Originals: art/faces/face_{15c,16c}_nolcd_old3.png (_old, _old2 taken).
- SwiftUI: ModelColors.voyager(band:lcd:) now takes the LCD colour; 15C / 16C pass ModelColors.greyLCD (0x898989),
  the 12C keeps the default greenLCD (0xA9AE99). Before this the constant was shared by all three.
  Segments unchanged: 0x22241E on drawn faces, 0x101410 @ 92 % over photo faces.
- Not changed: the PDF "Display" column fill ProgramDocumentPDF.lcd (0xDFE5D3, light tint, all models).
- Before/after: screens/lcd-{15c,16c}-{photo,drawn}-{before,after}.png (composited, sample digits).
- MARKETING_VERSION 0.6.2.
