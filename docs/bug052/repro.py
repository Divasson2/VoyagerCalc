import sys; sys.path.insert(0,'/workspace/MacVoyagerApp/core/tools')
from vcpy import Calc, L, info
FW='/workspace/Firmware/hp15c-3rom-mute120-fsm5-rel80-opt5cycle-debounce-menu-stopwatch-48fix-keys-batt-trim4-show-C8C8.bin'
def blank(c): return not c.text().strip()
def on(c):
    if blank(c): c.tap(30); c.ms(1500)
def off(c):
    if not blank(c): c.tap(30); c.ms(800)
def fresh(variant):
    c=Calc(FW,whole=True); c.ms(500)
    if L.vc_model_variant(c.c)!=variant:
        # C8C8: off, g-ENTER-ON, 4, pick (1 = 15.0? ) handled by vcpy.switch
        pass
    return c
def gmem(c):
    c.keys('g RCL'); t=c.text(); c.ms(2000); t2=c.text(); return t,t2
def app_load(c,img):   # CalculatorMachine.putMemory: on, load, off, on
    on(c); c.load(img); off(c); on(c)
def off_load(c,img):   # load while off, then ON (up to 3)
    off(c); c.load(img)
    for _ in range(3):
        c.tap(30); c.ms(1500)
        if not blank(c): break
for name in sys.argv[1:]:
    img=open(name,'rb').read()
    for how,fn in (('app putMemory',app_load),('load while off',off_load)):
        c=fresh(150); fn(c,img); d=c.text()
        before=bytes(img); off(c); after=c.mem(); on(c)
        ch=[i for i in range(0x100,0x7E0) if before[i]!=after[i]]
        t,t2=gmem(c)
        print(f'{name:22s} {how:15s} variant {L.vc_model_variant(c.c)} display {d!r:16} changed {len(ch):4d} {[hex(i) for i in ch[:6]]}  g MEM -> {t!r} / {t2!r}')
