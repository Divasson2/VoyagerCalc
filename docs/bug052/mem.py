import sys; sys.path.insert(0,'/workspace/MacVoyagerApp/core/tools'); sys.path.insert(0,'.')
from repro import *
E3='/workspace/Firmware/HP12c-multi-152-ext16-E3E3.bin'
def memshow(c):
    c.tap(c.code('g')); k=c.code('RCL'); L.vc_press_key(c.c,k); c.ms(400); t=c.text(); L.vc_release_key(c.c,k); c.ms(1500); return t.strip(), c.text().strip()
def mk(fw,pick):
    c=Calc(fw,whole=True); c.ms(500)
    if pick: c.switch(pick)
    on(c); return c
if __name__=='__main__':
  for fw,pick,lab in ((FW,None,'C8C8 15.0'),(FW,3,'C8C8 15.2'),(E3,3,'E3E3 15.2')):
    c=mk(fw,pick); print(lab,'own memory', memshow(c))
    for n in ('FinancePac.15c','read0_180315.bin','read2_180343.bin','read7_180843.bin'):
        c=mk(fw,pick); off_load(c,open(n,'rb').read()); print('   ',n, memshow(c))
