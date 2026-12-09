import sys; sys.path.insert(0,'/workspace/MacVoyagerApp/core/tools'); sys.path.insert(0,'.')
from repro import *
E3='/workspace/Firmware/HP12c-multi-152-ext16-E3E3.bin'
def mk(fw,pick):
    c=Calc(fw,whole=True); c.ms(500)
    if pick: c.switch(pick)
    on(c); return c
for fw,pick,lab in ((FW,None,'C8C8 15.0'),(FW,3,'C8C8 15.2'),(E3,3,'E3E3 15.2')):
    c=mk(fw,pick); v=L.vc_model_variant(c.c)
    t,_=gmem(c); print(f'{lab} (variant {v}) empty memory: g MEM -> {t!r}')
    for name in ('FinancePac.15c','read7_180843.bin','read0_180315.bin'):
        c=mk(fw,pick); off_load(c,open(name,'rb').read()); d=c.text()
        try: n=len([l for l in __import__('vcpy').program(c)])
        except Exception as e: n=str(e)
        t,_=gmem(c); print(f'   {name:20s} display {d!r} lines {n} g MEM -> {t!r}')
